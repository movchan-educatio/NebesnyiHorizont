extends "res://sceneries/BigLevel.gd"
## Карта №5 «Гірська ГЕС / Каньйон» (`mountain_dam`):
##   - 124 м гребля з вертикальним Dam Dive
##   - 3 наскрізні фізичні тунелі водоскидів
##   - ≤ 450 МБ RAM (процедурно-інстансована геометрія без важких GLB)
##   - Повна підтримка бойових місій, спецоперацій, РЕБ 2.0 (ретранслятор над каньйоном),
##     циклу доби й фізичного FLIR.

const DamBuilderScript := preload("res://maps/mountain_dam/scripts/mountain_dam_builder.gd")
const CareerScript := preload("res://scripts/career/career_progression.gd")
const ContractScript := preload("res://scripts/career/contract_manager.gd")

const DEFAULT_SPAWN := Vector3(0.0, 124.35, -5.5)
const COMBAT_SPAWN := Vector3(-128.0, 6.45, -245.0)

var _dam_world: Node3D = null
var _dam_gates_root: Node3D = null
var _dam_gate_triggers: Array[Area3D] = []
var _dam_gate_passed: Dictionary = {}
var _dam_next_gate: int = 0
var _dam_dive_lap_done: bool = false
var _dam_dive_start_sec: float = -1.0


static func clear_static_caches() -> void:
	DamBuilderScript.clear_static_caches()


func _map_path() -> String:
	return ""


func _apply_map_materials(_node: Node) -> void:
	pass


func _scatter_legacy_map(_instance: Node3D) -> void:
	pass


func _ready() -> void:
	MAP_GROUND_SAFE = 420.0
	MAP_FLIGHT_BOUND = 680.0
	MAP_AIR_SAFE = 540.0
	_ground_y = DamBuilderScript.TERRACE_Y
	set_meta("disable_procedural_grass", true)
	skip_material_upgrade = true
	super._ready()


func _terrain_height_at(x: float, z: float) -> float:
	return DamBuilderScript.terrain_height_at(x, z)


func _terrain_y(x: float, z: float) -> float:
	return DamBuilderScript.terrain_height_at(x, z)


func _is_water_at(x: float, z: float) -> bool:
	return DamBuilderScript.is_water(x, z)


func _load_map_async() -> void:
	var en := MenuUI.is_english()
	await _yield_load_frame(42.0,
			"MOUNTAIN HYDRO DAM & SPILLWAYS…" if en else "ГІРСЬКА ГЕС ТА ТУНЕЛІ ВОДОСКИДІВ…")
	_build_mountain_dam_scene()
	await _yield_load_frame(78.0,
			"DAM DIVE GATES & CANYON OPTICS…" if en else "ТРАСА DAM DIVE ТА ОПТИКА КАНЬЙОНУ…")


func _load_map() -> void:
	_build_mountain_dam_scene()


func _build_mountain_dam_scene() -> void:
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var fallback_col := get_node_or_null("Ground/CollisionShape3D") as CollisionShape3D
	if fallback_col != null:
		fallback_col.disabled = true

	var root := get_node_or_null("MapRoot") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "MapRoot"
		add_child(root)
	if _dam_world == null or not is_instance_valid(_dam_world):
		_dam_world = DamBuilderScript.build_world(root)

	# Place spawn on the Dam Crest for Freestyle/Dam Dive, or on Lower West Canyon Terrace for Combat
	var spawn_pos := DEFAULT_SPAWN if Global.play_mode != Global.PlayMode.COMBAT else COMBAT_SPAWN
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		respawn.global_position = spawn_pos
		respawn.rotation = Vector3.ZERO
	var drone_node := get_node_or_null("Drone") as Node3D
	if drone_node != null:
		drone_node.global_position = spawn_pos + Vector3.UP * 0.2
		drone_node.rotation = Vector3.ZERO

	_setup_dam_dive_gates()


func _setup_dam_dive_gates() -> void:
	if _dam_gates_root != null and is_instance_valid(_dam_gates_root):
		return
	_dam_gates_root = Node3D.new()
	_dam_gates_root.name = "DamDiveGates"
	add_child(_dam_gates_root)
	_dam_gate_triggers.clear()
	_dam_gate_passed.clear()
	_dam_next_gate = 0
	_dam_dive_lap_done = false

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.18, 0.92, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.16, 0.85, 1.0)
	ring_mat.emission_energy_multiplier = 2.4

	for i in range(DamBuilderScript.DAM_DIVE_GATES.size()):
		var g: Dictionary = DamBuilderScript.DAM_DIVE_GATES[i] as Dictionary
		var pos: Vector3 = g["pos"] as Vector3
		var rad := float(g["radius"])
		var area := Area3D.new()
		area.name = "DamGate_%02d" % (i + 1)
		area.position = pos
		area.rotation = Vector3(deg_to_rad(float(g["pitch"])), float(g["rot_y"]), 0.0)
		area.collision_layer = 0
		area.collision_mask = 1
		area.monitoring = true
		var sph := SphereShape3D.new()
		sph.radius = rad
		var cs := CollisionShape3D.new()
		cs.shape = sph
		area.add_child(cs)

		var mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = maxf(rad - 0.55, 2.0)
		torus.outer_radius = rad
		torus.rings = 18
		torus.ring_segments = 8
		mi.mesh = torus
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		mi.material_override = ring_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(mi)

		var gate_idx := i
		area.body_entered.connect(func(body: Node) -> void:
			_on_dam_gate_entered(gate_idx, body)
		)
		_dam_gates_root.add_child(area)
		_dam_gate_triggers.append(area)


func _on_dam_gate_entered(idx: int, body: Node) -> void:
	if body == null or not body.is_in_group("player_drone"):
		return
	if _dam_gate_passed.has(idx):
		return
	_dam_gate_passed[idx] = true
	if _dam_dive_start_sec < 0.0:
		_dam_dive_start_sec = float(Time.get_ticks_msec()) * 0.001
	var g: Dictionary = DamBuilderScript.DAM_DIVE_GATES[idx] as Dictionary
	_score += 120
	_set_flash("DAM DIVE %d/%d · %s" % [_dam_gate_passed.size(), DamBuilderScript.DAM_DIVE_GATES.size(), str(g.get("tag", ""))])
	if _dam_gate_passed.size() >= DamBuilderScript.DAM_DIVE_GATES.size() and not _dam_dive_lap_done:
		_dam_dive_lap_done = true
		CareerScript.increment_stat("dam_dives", 1, true)
		ContractScript.report_event("dam_dive_run", 1)
		_set_flash("DAM DIVE + SPILLWAYS COMPLETE! +500" if MenuUI.is_english() else "DAM DIVE ТА ТУНЕЛІ ГЕС ПРОЙДЕНО! +500")
		_score += 500


func get_tunnel_specs() -> Array[Dictionary]:
	return DamBuilderScript.SPILLWAY_TUNNELS


func get_dam_gate_count() -> int:
	return _dam_gate_triggers.size()
