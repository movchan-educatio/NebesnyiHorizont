class_name InfantryDefenseLevel
extends Node3D
## Combined-Arms Infantry & AA Mode running directly on any of the 5 real maps.
## Allows unrestricted movement on foot, 4 infantry/AA weapons, driving & firing
## a friendly armed GAZ Tigr combat vehicle, and engaging combined-arms waves
## (infantry squads, armored vehicles/MLRS/SPAAG, FPV drones, Shaheds, UAVs, helis).

const FpsPlayerScript = preload("res://combat/fps_bodycam/fps_player.gd")
const FpsTouchHudScript = preload("res://combat/fps_bodycam/fps_touch_hud.gd")
const BodycamOverlayScript = preload("res://scripts/util/bodycam_overlay.gd")
const FriendlyVehicleScript = preload("res://combat/fps_bodycam/friendly_combat_vehicle.gd")
const TracerScript = preload("res://combat/tracer.gd")
const FrontlineTerrainScript = preload("res://scripts/util/frontline_terrain.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")

const MENU_SCENE := "res://GUI/mobile/MobileMenu.tscn"
const TOTAL_WAVES := 5
const WAVE_BREAK_TIME := 5.0
const WAVE_TIMEOUT := 180.0
const TRACER_HIT_RADIUS := 1.5
const BETWEEN_WAVE_HEAL := 30.0

const MAP_SCENES := {
	"promzona_plavni": "res://sceneries/PromzonaPlavniLevel.tscn",
	"airport": "res://sceneries/AirportLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
	"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
	"oilrig": "res://sceneries/OilRigLevel.tscn",
}
const MAP_ANCHORS := {
	"promzona_plavni": Vector3(-60.0, 2.0, -90.0),
	"airport": Vector3(0.0, 0.25, 118.0),
	"ruins": Vector3(25.0, 0.30, 72.0),
	"lis_forest_freestyle": Vector3(-164.0, 10.0, 184.0),
	"oilrig": Vector3(0.0, 52.0, 0.0),
}

## Combined-arms wave composition: [fpv, shahed, recon_uav, heli, riflemen, ground_armor_list]
const WAVES := [
	[2, 0, 0, 0, 4, ["btr8"]],
	[2, 1, 0, 0, 5, ["bmp", "mlrs"]],
	[2, 0, 1, 0, 5, ["tank", "spaag"]],
	[3, 1, 1, 1, 6, ["bmp", "mlrs"]],
	[3, 2, 1, 2, 6, ["tank", "spaag", "btr8"]],
]


class _ArmedState:
	extends RefCounted
	var state_armed := true
	var flight_mode := 0


class _DroneProxy:
	extends Node3D
	var flight_controller: RefCounted = _ArmedState.new()
	var linear_velocity := Vector3.ZERO


var frontline_map: String = "promzona_plavni"
var player: CharacterBody3D = null
var friendly_vehicle: CharacterBody3D = null
var hud: CanvasLayer = null
var bodycam: CanvasLayer = null

var _world_host: Node3D = null
var _anchor: Vector3 = Vector3(-8.0, 2.0, 56.0)
var _outpost: Node3D = null
var _fallback_env_built := false
var _proxy: _DroneProxy = null
var _state: int = 0  # 0=INTRO, 1=WAVE, 2=BREAK, 3=ENDED
var _state_time: float = 1.0
var _wave: int = 0
var _wave_time: float = 0.0
var _queue: Array[Dictionary] = []
var _enemies: Array[Node3D] = []
var _resolved: Dictionary = {}
var _kills: int = 0
var _score: int = 0
var _hud_tick: float = 0.0
var _exiting: bool = false
var _tc_touched: bool = false
var _saved_tc_enabled: bool = false
var _banner_layer: CanvasLayer = null
var _banner: Label = null
var _banner_time: float = 0.0
var _overlay_layer: CanvasLayer = null
var _pause_layer: CanvasLayer = null


func _ready() -> void:
	_isolate_touch_controls()
	frontline_map = _resolve_map_id()
	_anchor = MAP_ANCHORS.get(frontline_map, Vector3(-8.0, 2.0, 56.0))
	_spawn_player()
	_build_banner()
	_show_banner(_txt("ПІХОТНО-ШТУРМОВИЙ БІЙ", "COMBINED ARMS ASSAULT"))
	_update_hud_info()
	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and not Global.is_connected("hud_layout_changed", Callable(self, "_on_hud_layout_changed")):
		Global.connect("hud_layout_changed", Callable(self, "_on_hud_layout_changed"))
	_on_hud_layout_changed()
	await _boot_real_map()
	await _dismiss_global_loading_overlay()


func _dismiss_global_loading_overlay() -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
	if overlay != null and is_instance_valid(overlay):
		await tree.process_frame
		if not is_inside_tree() or not is_instance_valid(self):
			return
		await tree.process_frame
		if is_instance_valid(overlay):
			overlay.queue_free()


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null and tree.root != null:
		var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
		if overlay != null and is_instance_valid(overlay):
			overlay.queue_free()
	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and Global.is_connected("hud_layout_changed", Callable(self, "_on_hud_layout_changed")):
		Global.disconnect("hud_layout_changed", Callable(self, "_on_hud_layout_changed"))
	if Global.has_meta("infantry_host_world"):
		Global.remove_meta("infantry_host_world")
	TracerScript.clear_pool()
	DestructionFx.clear_caches()
	if not _tc_touched:
		return
	_tc_touched = false
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and is_instance_valid(tc) and tc.has_method("set_enabled"):
		tc.call("set_enabled", _saved_tc_enabled)


func _on_hud_layout_changed() -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.modulate.a = HudLayoutManagerScript.get_global_opacity()


func _resolve_map_id() -> String:
	var env_m := OS.get_environment("INFANTRY_MAP").strip_edges()
	if not env_m.is_empty() and MAP_SCENES.has(env_m):
		return env_m
	var im := str(Global.menu_settings.get("infantry_map", "")).strip_edges()
	if not im.is_empty() and MAP_SCENES.has(im):
		return im
	var sm := str(Global.menu_settings.get("selected_map", "promzona_plavni")).strip_edges()
	if MAP_SCENES.has(sm):
		return sm
	return "promzona_plavni"


func _txt(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


# ------------------------------------------------------------ touch isolation
func _isolate_touch_controls() -> void:
	var tc := get_node_or_null("/root/TouchControls")
	if tc == null:
		return
	_saved_tc_enabled = bool(tc.get("enabled"))
	_tc_touched = true
	if tc.has_method("set_enabled"):
		tc.call("set_enabled", false)
	if tc is CanvasLayer:
		(tc as CanvasLayer).visible = false


# --------------------------------------------------------------- real world
func _boot_real_map() -> void:
	var scene_path := str(MAP_SCENES.get(frontline_map, ""))
	var loaded := false
	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var ps := load(scene_path) as PackedScene
		if ps != null:
			Global.set_meta("infantry_host_world", true)
			_world_host = ps.instantiate() as Node3D
			if _world_host != null:
				_world_host.name = "WorldHost"
				add_child(_world_host)
				move_child(_world_host, 0)
				for _f in range(45):
					await get_tree().physics_frame
					if bool(_world_host.get_meta("infantry_world_ready", false)):
						loaded = true
						break
			if Global.has_meta("infantry_host_world"):
				Global.remove_meta("infantry_host_world")
	if not loaded:
		_build_fallback_environment()
		_build_fallback_ground()

	# Resolve safe walkable spawn on the real map
	if frontline_map == "oilrig" and _world_host != null and _world_host.has_method("_find_oilrig_spawn"):
		var osp: Vector3 = _world_host.call("_find_oilrig_spawn")
		if osp.y > 4.0:
			_anchor = osp + Vector3(0.0, 0.35, 0.0)
	else:
		var gy := _find_ground_y(_anchor.x, _anchor.z)
		_anchor = Vector3(_anchor.x, gy + 0.15, _anchor.z)

	if player != null and is_instance_valid(player):
		player.global_position = _anchor
		player.set("velocity", Vector3.ZERO)
		if player.has_method("set_ground_sampler"):
			player.call("set_ground_sampler", Callable(self, "_find_ground_y"), _anchor)
		# Face combat sector (-Z)
		player.rotation.y = 0.0

	_build_staging_cover()
	_spawn_friendly_vehicle()
	_state_time = 0.25


func _find_ground_y(x: float, z: float) -> float:
	if frontline_map == "airport":
		return 0.12
	if frontline_map == "promzona_plavni":
		return FrontlineTerrainScript.height_at("promzona_plavni", x, z)
	if _world_host != null and is_instance_valid(_world_host) and _world_host.has_method("_find_ground_y"):
		var val := float(_world_host.call("_find_ground_y", x, z))
		if frontline_map != "oilrig" or val > 4.0:
			return val
	var w3d := get_world_3d()
	var space := w3d.direct_space_state if w3d != null else null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 220.0, z), Vector3(x, -40.0, z))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return (hit["position"] as Vector3).y
	return _anchor.y


func _build_fallback_environment() -> void:
	if _fallback_env_built:
		return
	_fallback_env_built = true
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.68, 0.76, 0.82)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.name = "FallbackEnvironment"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "FallbackSun"
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.25
	add_child(sun)


func _build_fallback_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "FallbackGround"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900.0, 900.0)
	mi.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.28, 0.33, 0.18)
	mi.material_override = gm
	body.add_child(mi)


# ----------------------------------------------------------- tactical staging
func _build_staging_cover() -> void:
	if _outpost != null and is_instance_valid(_outpost):
		_outpost.queue_free()
	_outpost = Node3D.new()
	_outpost.name = "Outpost"
	add_child(_outpost)

	const CLUSTER_PATH := "res://Assets/Drones/hangar_diorama/sandbag_cluster.glb"
	const CRATE_PATH := "res://Assets/Drones/hangar_diorama/ammo_crate_wood.glb"
	const RADIO_PATH := "res://Assets/Drones/hangar_diorama/tactical_radio.glb"

	# Open forward low L-cover sandbags (NEVER an enclosed perimeter wall!)
	for off in [
		Vector3(-2.6, 0.0, -3.4), Vector3(-0.9, 0.0, -3.7),
		Vector3(0.9, 0.0, -3.7), Vector3(2.6, 0.0, -3.4),
	]:
		var sp := Vector3(_anchor.x + off.x, _find_ground_y(_anchor.x + off.x, _anchor.z + off.z) + 0.02, _anchor.z + off.z)
		var bag := _load_glb(CLUSTER_PATH)
		if bag != null:
			bag.scale = Vector3.ONE * 1.65
			bag.position = sp
			_outpost.add_child(bag)

	var cx := _anchor.x - 2.8
	var cz := _anchor.z - 1.5
	var crate := _load_glb(CRATE_PATH)
	if crate != null:
		crate.position = Vector3(cx, _find_ground_y(cx, cz), cz)
		_outpost.add_child(crate)
	var rx := _anchor.x - 3.6
	var rz := _anchor.z - 1.1
	var radio := _load_glb(RADIO_PATH)
	if radio != null:
		radio.position = Vector3(rx, _find_ground_y(rx, rz), rz)
		_outpost.add_child(radio)


func _load_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _spawn_friendly_vehicle() -> void:
	if frontline_map == "oilrig":
		return
	if friendly_vehicle != null and is_instance_valid(friendly_vehicle):
		friendly_vehicle.queue_free()
	var vx := _anchor.x + 8.5
	var vz := _anchor.z - 1.2
	var vy := _find_ground_y(vx, vz) + 0.15
	friendly_vehicle = FriendlyVehicleScript.new()
	friendly_vehicle.name = "FriendlyTigr"
	friendly_vehicle.setup(Callable(self, "_find_ground_y"))
	add_child(friendly_vehicle)
	friendly_vehicle.global_position = Vector3(vx, vy, vz)
	friendly_vehicle.rotation.y = deg_to_rad(-18.0)
	if friendly_vehicle.has_signal("hit_confirmed") and hud != null and hud.has_method("_on_hit_confirmed"):
		friendly_vehicle.connect("hit_confirmed", Callable(hud, "_on_hit_confirmed"))


# ------------------------------------------------------------------ player
func _spawn_player() -> void:
	_proxy = _DroneProxy.new()
	_proxy.name = "Drone"
	add_child(_proxy)

	player = FpsPlayerScript.new()
	player.name = "FpsPlayer"
	player.add_to_group("player")
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	add_child(player)
	player.global_position = _anchor
	player.connect("player_died", _on_player_died)
	if player.has_method("set_ground_sampler"):
		player.call("set_ground_sampler", Callable(self, "_find_ground_y"), _anchor)

	hud = FpsTouchHudScript.new()
	hud.name = "FpsTouchHud"
	add_child(hud)
	hud.call("setup", player, self)
	# Real body-camera rendering: wide-angle lens + recorder OSD on its own
	# CanvasLayer (11), underneath the touch HUD so the controls stay readable.
	bodycam = BodycamOverlayScript.new()
	bodycam.name = "BodycamOverlay"
	add_child(bodycam)
	bodycam.call("setup", player)
	# The hamburger button must open the pause menu (FpsTouchHud._request_menu
	# calls open_pause_menu on this level).  It used to be wired straight to
	# exit_to_menu(), which freed the whole level in the middle of the HUD's
	# own input handler and produced the "game crashes" report.


func _on_player_died() -> void:
	_end_battle(false)


# -------------------------------------------------------------------- waves
func _process(delta: float) -> void:
	if _state == 3:
		return
	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.0 and _banner != null:
			_banner.visible = false
	match _state:
		0, 2:
			_state_time -= delta
			if _state_time <= 0.0:
				_start_wave(_wave + 1)
		1:
			_process_wave(delta)
	_hud_tick -= delta
	if _hud_tick <= 0.0:
		_hud_tick = 0.2
		_update_hud_info()


func _physics_process(_delta: float) -> void:
	if _proxy != null and player != null and is_instance_valid(player):
		_proxy.global_position = player.global_position + Vector3(0.0, 1.2, 0.0)
		_proxy.linear_velocity = player.velocity
	if _state != 3:
		_check_tracer_hits()


func _check_tracer_hits() -> void:
	if player == null or not bool(player.get("alive")):
		return
	var in_veh := bool(player.get("in_vehicle")) and friendly_vehicle != null \
			and is_instance_valid(friendly_vehicle) and not bool(friendly_vehicle.get("is_destroyed"))
	var target_pt := (friendly_vehicle.global_position + Vector3(0.0, 1.4, 0.0)) if in_veh \
			else (player.global_position + Vector3(0.0, 1.2, 0.0))
	var hit_rad := 3.4 if in_veh else TRACER_HIT_RADIUS
	for t in get_tree().get_nodes_in_group("aa_tracer"):
		var tracer := t as Node3D
		if tracer == null or not tracer.visible or bool(tracer.get("player_friendly")):
			continue
		if tracer.global_position.distance_to(target_pt) > hit_rad:
			continue
		if in_veh:
			friendly_vehicle.call("take_damage", float(tracer.get("damage")), target_pt)
		else:
			player.call("take_damage", float(tracer.get("damage")), target_pt)
		if tracer.has_method("release_to_pool"):
			tracer.call("release_to_pool")
		else:
			tracer.queue_free()


func _start_wave(wave_idx: int) -> void:
	wave_idx = clampi(wave_idx, 1, TOTAL_WAVES)
	_wave = wave_idx
	_state = 1
	_wave_time = 0.0
	_queue.clear()
	var comp: Array = WAVES[wave_idx - 1]
	# Immediate air targets first so air defense + automated QA engage smoothly.
	for i in range(int(comp[0])):
		_queue.append({"t": 0.25 + float(i) * 1.4, "type": "fpv"})
	for i in range(int(comp[4])):
		_queue.append({"t": 0.4 + float(i) * 0.5, "type": "rifleman", "idx": i})
	if frontline_map != "oilrig":
		var armors: Array = comp[5]
		for i in range(armors.size()):
			_queue.append({"t": 0.5 + float(i) * 1.2, "type": "armor", "variant": str(armors[i]), "idx": i})
	for i in range(int(comp[1])):
		_queue.append({"t": 1.5 + float(i) * 1.4, "type": "shahed"})
	for i in range(int(comp[2])):
		_queue.append({"t": 1.8 + float(i) * 1.2, "type": "recon_uav"})
	for i in range(int(comp[3])):
		_queue.append({"t": 2.2 + float(i) * 1.8, "type": "heli"})
	_show_banner(_txt("ХВИЛЯ %d / %d", "WAVE %d / %d") % [wave_idx, TOTAL_WAVES])
	_update_hud_info()


func _process_wave(delta: float) -> void:
	_wave_time += delta
	var i := 0
	while i < _queue.size():
		if float(_queue[i]["t"]) <= _wave_time:
			_spawn_queued(_queue[i])
			_queue.remove_at(i)
		else:
			i += 1
	if not _queue.is_empty():
		return
	if _alive_count() == 0:
		_finish_wave()
	elif _wave_time > WAVE_TIMEOUT:
		for e in _enemies:
			if is_instance_valid(e) and not _resolved.has(e.get_instance_id()):
				e.queue_free()
		_enemies.clear()
		_finish_wave()


func _finish_wave() -> void:
	_enemies.clear()
	_resolved.clear()
	if _wave >= TOTAL_WAVES:
		_end_battle(true)
		return
	_state = 2
	_state_time = WAVE_BREAK_TIME
	if player != null and bool(player.get("alive")):
		var max_hp := float(player.get("max_health"))
		player.set("health", minf(float(player.get("health")) + BETWEEN_WAVE_HEAL, max_hp))
		player.emit_signal("health_changed", float(player.get("health")), max_hp)
	if friendly_vehicle != null and is_instance_valid(friendly_vehicle) and not bool(friendly_vehicle.get("is_destroyed")):
		var vmax := float(friendly_vehicle.get("max_health"))
		friendly_vehicle.set("health", minf(float(friendly_vehicle.get("health")) + 60.0, vmax))
	_show_banner(_txt("ХВИЛЮ %d ВІДБИТО", "WAVE %d CLEARED") % _wave)


func _alive_count() -> int:
	var n := 0
	for e in _enemies:
		if is_instance_valid(e) and not _resolved.has(e.get_instance_id()):
			n += 1
	return n


func _on_enemy_destroyed(points: int, enemy: Node3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if _resolved.has(id):
		return
	_resolved[id] = true
	if bool(enemy.get("impacted_player")):
		return
	_kills += 1
	_score += points


func _spawn_queued(item: Dictionary) -> void:
	var kind_s := str(item.get("type", "fpv"))
	var angle := randf_range(-1.25, 1.25) - PI * 0.5  # forward arc (-Z relative to anchor)
	match kind_s:
		"fpv":
			_spawn_fpv(randf() * TAU)
		"shahed":
			_spawn_air_vehicle(Vehicle.Kind.SHAHED, "", randf() * TAU, 16.5 + float(_wave) * 0.8, 38.0)
		"recon_uav":
			_spawn_air_vehicle(Vehicle.Kind.SHAHED, "recon_uav", randf() * TAU, Vehicle.RECON_ORBIT_SPEED, randf_range(58.0, 82.0))
		"heli":
			_spawn_air_vehicle(Vehicle.Kind.HELI, "", randf() * TAU, 11.0, 44.0)
		"rifleman":
			_spawn_rifleman(int(item.get("idx", 0)), angle)
		"armor":
			_spawn_ground_vehicle(str(item.get("variant", "btr8")), int(item.get("idx", 0)))


func _spawn_fpv(angle: float) -> void:
	var e := EnemyKamikazeDrone.new()
	e.variant = randi() % 2
	e.hostile = true
	e.move_speed = 14.0 + float(_wave) * 1.4
	e.dive_speed = 16.0 + float(_wave) * 1.8
	e.cruise_height = 36.0
	add_child(e)
	var r := randf_range(140.0, 185.0)
	e.global_position = Vector3(_anchor.x + cos(angle) * r, _anchor.y + randf_range(34.0, 54.0), _anchor.z + sin(angle) * r)
	e.set("_target", player)
	e.add_to_group("enemy_fpv_drone")
	e.add_to_group("air_target")
	e.destroyed.connect(_on_enemy_destroyed.bind(e))
	e.look_at(Vector3(_anchor.x, e.global_position.y - 8.0, _anchor.z), Vector3.UP)
	_enemies.append(e)


func _spawn_air_vehicle(kind: int, variant: String, angle: float, speed: float, height: float) -> void:
	var v := Vehicle.new()
	v.kind = kind
	v.variant = variant
	v.move_speed = speed
	v.hostile = true
	v.cruise_height = _anchor.y + height
	var radius := 130.0 if variant == "recon_uav" else 115.0
	var waypoints: Array = []
	for k in range(8):
		var a := angle + float(k) / 8.0 * TAU
		waypoints.append(Vector3(_anchor.x + cos(a) * radius, 0.0, _anchor.z + sin(a) * radius))
	add_child(v)
	var first: Vector3 = waypoints[0]
	v.global_position = Vector3(first.x, _anchor.y + height, first.z)
	v.set_waypoints(waypoints)
	v.add_to_group("vehicle")
	v.add_to_group("air_target")
	if kind == Vehicle.Kind.HELI:
		v.add_to_group("heli")
	elif variant == "recon_uav":
		v.add_to_group("recon_uav")
	else:
		v.add_to_group("shahed")
	v.destroyed.connect(_on_enemy_destroyed.bind(v))
	_enemies.append(v)


func _clear_ruins_spawn(pos: Vector3, margin: float = 2.6) -> Vector3:
	if frontline_map != "ruins":
		return pos
	var ruins_cls := load("res://sceneries/RuinsLevel.gd")
	var excl: Variant = ruins_cls.get("BUILDING_EXCLUSIONS") if ruins_cls != null else null
	if not (excl is Array):
		return pos
	var p := pos
	for _pass in range(3):
		for rect in excl as Array:
			if not (rect is Array) or (rect as Array).size() < 4:
				continue
			var x0 := float(rect[0]) - margin
			var z0 := float(rect[1]) - margin
			var x1 := float(rect[2]) + margin
			var z1 := float(rect[3]) + margin
			if p.x >= x0 and p.x <= x1 and p.z >= z0 and p.z <= z1:
				var dl := absf(p.x - x0)
				var dr := absf(x1 - p.x)
				var dt := absf(p.z - z0)
				var db := absf(z1 - p.z)
				var m := minf(minf(dl, dr), minf(dt, db))
				if m == dl:
					p.x = x0 - 0.5
				elif m == dr:
					p.x = x1 + 0.5
				elif m == dt:
					p.z = z0 - 0.5
				else:
					p.z = z1 + 0.5
	return p


func _spawn_rifleman(idx: int, angle: float) -> void:
	var s := EnemyRifleman.new()
	s.max_health = 45.0
	var r := randf_range(34.0, 62.0) + float(idx) * 4.5
	var sx := _anchor.x + cos(angle) * r
	var sz := _anchor.z + sin(angle) * r
	if frontline_map == "oilrig":
		sx = _anchor.x + randf_range(-12.0, 12.0)
		sz = _anchor.z - randf_range(12.0, 22.0)
	var clean := _clear_ruins_spawn(Vector3(sx, 0.0, sz), 2.8)
	sx = clean.x
	sz = clean.z
	var sy := _find_ground_y(sx, sz)
	add_child(s)
	s.global_position = Vector3(sx, sy, sz)
	s.add_to_group("infantry_enemy")
	s.add_to_group("ground_enemy")
	s.add_to_group("combat_target")
	if s.has_method("set_patrol"):
		s.call("set_patrol", Vector3(sx, sy, sz), Vector3(1.0, 0.0, 0.3).normalized(), 8.0, 2.2)
	s.destroyed.connect(_on_enemy_destroyed.bind(s))
	_enemies.append(s)


func _spawn_ground_vehicle(variant: String, idx: int) -> void:
	var v := Vehicle.new()
	v.variant = variant
	match variant:
		"tank":
			v.kind = Vehicle.Kind.TANK
			v.max_health = 240.0
		"bmp":
			v.kind = Vehicle.Kind.BMP
			v.max_health = 200.0
		"spaag":
			v.kind = Vehicle.Kind.SAM
			v.max_health = 210.0
		"mlrs":
			v.kind = Vehicle.Kind.TRUCK
			v.max_health = 170.0
		_:
			v.kind = Vehicle.Kind.APC
			v.max_health = 190.0
	v.hostile = true
	v.move_speed = 6.5
	var side_x := -38.0 + float(idx) * 52.0 + randf_range(-10.0, 10.0)
	var dist_z := -randf_range(68.0, 108.0)
	var cx := _anchor.x + side_x
	var cz := _anchor.z + dist_z
	var wps := [
		_clear_ruins_spawn(Vector3(cx - 22.0, 0.0, cz), 4.0),
		_clear_ruins_spawn(Vector3(cx + 22.0, 0.0, cz - 14.0), 4.0),
		_clear_ruins_spawn(Vector3(cx + 18.0, 0.0, cz + 12.0), 4.0),
		_clear_ruins_spawn(Vector3(cx - 18.0, 0.0, cz + 10.0), 4.0),
	]
	add_child(v)
	var gy := _find_ground_y(wps[0].x, wps[0].z)
	v.global_position = Vector3(wps[0].x, gy, wps[0].z)
	v.set_waypoints(wps)
	v.add_to_group("vehicle")
	v.add_to_group("ground_enemy")
	v.add_to_group("combat_target")
	v.destroyed.connect(_on_enemy_destroyed.bind(v))
	_enemies.append(v)


func _update_hud_info() -> void:
	if hud == null or not is_instance_valid(hud):
		return
	hud.call("set_wave_info", _wave, TOTAL_WAVES, _alive_count() + _queue.size(), _score)


# ------------------------------------------------------------------ banner
func _build_banner() -> void:
	_banner_layer = CanvasLayer.new()
	_banner_layer.layer = 25
	add_child(_banner_layer)
	_banner = Label.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 90.0
	_banner.offset_left = -280.0
	_banner.offset_right = 280.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_override("font", VoltThemeScript.font_display())
	_banner.add_theme_font_size_override("font_size", 26)
	_banner.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_banner.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_banner_layer.add_child(_banner)


func _show_banner(text: String) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.visible = true
	_banner_time = 2.6


# --------------------------------------------------------------- end screen
func _end_battle(victory: bool) -> void:
	if _state == 3:
		return
	_state = 3
	_queue.clear()
	if _banner != null:
		_banner.visible = false
	if player != null and is_instance_valid(player):
		if player.has_method("exit_vehicle"):
			player.call("exit_vehicle")
		player.set("firing", false)
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
	if hud != null and is_instance_valid(hud):
		hud.visible = false
		hud.set_process_input(false)
		hud.call("_release_all")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_end_overlay(victory)


func _build_end_overlay(victory: bool) -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 40
	add_child(_overlay_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(center)

	var accent := VoltThemeScript.GOOD if victory else VoltThemeScript.DANGER
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(VoltThemeScript.SURFACE_SOLID, accent, 2, 16, 28, 20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(340.0, 0.0)
	panel.add_child(box)

	var title := Label.new()
	title.text = _txt("ПЕРЕМОГА", "VICTORY") if victory else _txt("ПОРАЗКА", "DEFEAT")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", accent)
	box.add_child(title)

	var stats := Label.new()
	var reached := _wave if not victory else TOTAL_WAVES
	stats.text = "%s %d / %d\n%s %d\n%s %d" % [
		_txt("ХВИЛЯ", "WAVE"), reached, TOTAL_WAVES,
		_txt("ЗНИЩЕНО", "KILLS"), _kills,
		_txt("РАХУНОК", "SCORE"), _score]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_override("font", VoltThemeScript.font_mono())
	stats.add_theme_font_size_override("font_size", 16)
	stats.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	box.add_child(stats)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	var restart := _make_overlay_button(_txt("ЗНОВУ", "RESTART"), "primary")
	restart.pressed.connect(_on_restart_pressed)
	row.add_child(restart)
	var menu := _make_overlay_button(_txt("МЕНЮ", "MENU"), "secondary")
	menu.pressed.connect(_on_menu_pressed)
	row.add_child(menu)


func _make_overlay_button(text: String, variant: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150.0, 52.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	VoltThemeScript.apply_button_variant(b, variant, 10, 14, 8)
	return b


func _on_restart_pressed() -> void:
	if _exiting:
		return
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	exit_to_menu()


# --------------------------------------------------------------- pause menu
func open_pause_menu() -> void:
	if _state == 3 or _exiting:
		return
	if hud != null and is_instance_valid(hud) and hud.has_method("is_editing") and bool(hud.call("is_editing")):
		return
	if _pause_layer == null or not is_instance_valid(_pause_layer):
		_build_pause_overlay()
	_pause_layer.visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause_menu() -> void:
	if _pause_layer != null and is_instance_valid(_pause_layer):
		_pause_layer.visible = false
	get_tree().paused = false


func _build_pause_overlay() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "InfantryPauseLayer"
	_pause_layer.layer = 50
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		VoltThemeScript.panel_box(VoltThemeScript.SURFACE_SOLID, VoltThemeScript.YELLOW_BORDER, 2, 16, 28, 22))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(340.0, 0.0)
	panel.add_child(box)

	var title := Label.new()
	title.text = _txt("ПАУЗА // ПІХОТА І ТЕХНІКА", "PAUSE // COMBINED ARMS")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	box.add_child(title)

	var resume_btn := _make_overlay_button(_txt("ПРОДОВЖИТИ БІЙ", "RESUME COMBAT"), "primary")
	resume_btn.pressed.connect(close_pause_menu)
	box.add_child(resume_btn)

	var hud_btn := _make_overlay_button(_txt("НАЛАШТУВАТИ HUD", "CUSTOMIZE HUD"), "secondary")
	hud_btn.pressed.connect(func():
		close_pause_menu()
		if hud != null and is_instance_valid(hud) and hud.has_method("open_hud_editor"):
			hud.call("open_hud_editor")
	)
	box.add_child(hud_btn)

	var restart_btn := _make_overlay_button(_txt("ЗНОВУ", "RESTART"), "secondary")
	restart_btn.pressed.connect(_on_restart_pressed)
	box.add_child(restart_btn)

	var menu_btn := _make_overlay_button(_txt("ДО ГОЛОВНОГО МЕНЮ", "MAIN MENU"), "danger")
	menu_btn.pressed.connect(func():
		close_pause_menu()
		exit_to_menu()
	)
	box.add_child(menu_btn)


# -------------------------------------------------------------------- exit
func exit_to_menu() -> void:
	if _exiting:
		return
	_exiting = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null or not is_instance_valid(player):
		return
	if hud != null and is_instance_valid(hud) and hud.has_method("is_editing") and bool(hud.call("is_editing")):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_1: player.call("select_weapon", 0)
		KEY_2: player.call("select_weapon", 1)
		KEY_3: player.call("select_weapon", 2)
		KEY_4: player.call("select_weapon", 3)
		KEY_R: player.call("request_reload")
		KEY_E:
			if player.has_method("toggle_vehicle"):
				player.call("toggle_vehicle")
		KEY_ESCAPE:
			if _pause_layer != null and is_instance_valid(_pause_layer) and _pause_layer.visible:
				close_pause_menu()
			else:
				open_pause_menu()
