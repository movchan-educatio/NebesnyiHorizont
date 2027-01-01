## Ground & aerial combat vehicle (T-72 tank / BMP-2M / BTR-90 / GAZ Tigr /
## SAM launcher / Apache helicopter / Shahed-136) that patrols waypoints with
## unit-specific tactical behavior, strict terrain grounding, and forward-only
## locomotion.
class_name Vehicle
extends AnimatableBody3D

signal destroyed(points: int)

enum Kind {TANK, APC, TRUCK, BMP, SAM, HELI, SHAHED}
enum ShahedPhase {PATROL, APPROACH, DIVE, OVERSHOOT}

const SHAHED_ACQUIRE_RANGE := 210.0
const SHAHED_BREAK_OFF_RANGE := 265.0
const SHAHED_DIVE_RANGE := 96.0
const SHAHED_DIVE_PASS_TIMEOUT := 4.6
const SHAHED_RECOVERY_TIME := 2.0

## Authored GLB models for all combat vehicle types.
const MODEL_PATHS := {
	Kind.TANK: "res://Assets/vehicles/low_poly_t-72_tank_-_game_ready.glb",
	Kind.BMP: "res://Assets/vehicles/low-poly_bmp-2m.glb",
	Kind.APC: "res://Assets/vehicles/btr-90_ussr.glb",
	Kind.TRUCK: "res://Assets/vehicles/gaz_tigr_low_poly.glb",
	Kind.SAM: "res://Assets/vehicles/btr-90_ussr.glb",
	Kind.HELI: "res://Assets/vehicles/apache_hecu_half-life.glb",
	Kind.SHAHED: "res://Assets/Drones/shahed-136.glb",
}
const MOBILE_HELI_MODEL := "res://Assets/vehicles/apache_hecu_half-life_mobile.glb"
# Cage geometry shares the grounded, forward-facing hull frame in metres.
const CAGE_MODULES := {
	Kind.TANK: {"path": "res://Assets/vehicles/cope_cage_t72.glb", "length": 9.2},
	Kind.BMP: {"path": "res://Assets/vehicles/cope_cage_bmp2m.glb", "length": 7.2},
	Kind.APC: {"path": "res://Assets/vehicles/cope_cage_btr90.glb", "length": 8.2},
}
const MOBILE_TARGET_SCALE := 1.20
const GLOBAL_VEHICLE_SCALE := 1.80
const VEHICLE_GROUND_BOUND := 152.0
const VEHICLE_AIR_BOUND := 168.0
const MODEL_SIZE := {
	Kind.TANK: 11.04,
	Kind.BMP: 8.64,
	Kind.APC: 9.84,
	Kind.TRUCK: 6.72,
	Kind.SAM: 9.84,
	Kind.HELI: 19.8,
	Kind.SHAHED: 6.20,
}
const MODEL_PITCH := {}
## Calibrated yaw so every authored GLB model has its visual front (gun barrel,
## nose, hood, cockpit, warhead) pointing strictly along -Z (Godot forward).
const MODEL_YAW := {
	Kind.TANK: 0.0,
	Kind.BMP: PI,
	Kind.APC: PI * 0.5,
	Kind.TRUCK: PI,
	Kind.SAM: PI * 0.5,
	Kind.HELI: PI,
	Kind.SHAHED: PI,
}
const MODEL_OFFSET := {}
## Axis of the Shahed's pusher prop (mesh-space x, z) and the share of its
## length, measured from the tail, that holds the blades.
const SHAHED_PROP_HUB := Vector2(-0.003, 0.19)
const SHAHED_PROP_DEPTH := 0.0195
const SHAHED_PROP_RADIUS := 0.27
const PUSHER_SPIN := 35.0
const MODEL_BOX := {
	Kind.TANK: Vector3(4.32, 2.88, 9.12),
	Kind.BMP: Vector3(3.84, 2.88, 8.16),
	Kind.APC: Vector3(3.72, 3.12, 9.36),
	Kind.TRUCK: Vector3(2.88, 2.88, 6.48),
	Kind.SAM: Vector3(3.84, 4.32, 9.36),
}
const ENGINE_DB := {
	Kind.TANK: -2.0, Kind.BMP: -3.5, Kind.APC: -4.0, Kind.TRUCK: -5.0,
	Kind.SAM: -3.0, Kind.HELI: -1.5, Kind.SHAHED: -2.0,
}
## Extra model variants that reuse the behaviour of a base Kind (APC / TRUCK /
## SAM) but swap in a dedicated GLB.  They carry their own wheels and tracks, so
## the procedural wheel/belt overlays are skipped.  `yaw` rotates the GLB so its
## front points along -Z.
const VARIANTS := {
	"btr8": {"kind": Kind.APC, "path": "res://Assets/vehicles/btr8_carrier.glb",
		"size": 9.12, "yaw": PI, "box": Vector3(3.72, 4.32, 9.0),
		"hp": 300.0, "points": 380, "tint": Color(0.92, 0.95, 0.86)},
	"mtsm": {"kind": Kind.APC, "path": "res://Assets/vehicles/mtsm_transporter.glb",
		"size": 9.6, "yaw": 0.0, "box": Vector3(4.2, 5.16, 9.6),
		"hp": 260.0, "points": 320, "tint": Color(0.95, 0.97, 0.90)},
	"ural": {"kind": Kind.TRUCK, "path": "res://Assets/vehicles/ural_4320.glb",
		"size": 9.36, "yaw": PI, "box": Vector3(3.24, 3.72, 9.36),
		"hp": 200.0, "points": 260, "tint": Color(0.95, 0.97, 0.90)},
	"oreshnik": {"kind": Kind.SAM, "path": "res://Assets/vehicles/oreshnik_launcher.glb",
		"size": 13.2, "yaw": 0.0, "box": Vector3(3.24, 2.88, 13.2),
		"hp": 520.0, "points": 900, "tint": Color(0.95, 0.97, 0.92)},
	## Cruise missile: reuses the rail-flown SHAHED air behaviour (air_target
	## group, proximity fuse, cinematic aerial crash) but uses the authored
	## low-poly missile GLB.  nose points -Z, so yaw stays at 0.
	"cruise_missile": {"kind": Kind.SHAHED,
		"path": "res://Assets/combat/cruise_missile.glb",
		"size": 7.68, "yaw": 0.0, "box": Vector3(4.08, 1.92, 7.68),
		"hp": 150.0, "points": 420, "tint": Color(0.92, 0.96, 0.88),
		"keep_authored_colors": true},
	"mlrs": {"kind": Kind.TRUCK, "path": "res://Assets/vehicles/enemy_mlrs.glb",
		"size": 7.4, "yaw": 0.0, "box": Vector3(2.6, 3.1, 7.4),
		"hp": 220.0, "points": 520, "tint": Color(0.95, 0.96, 0.92)},
	"spaag": {"kind": Kind.SAM, "path": "res://Assets/vehicles/enemy_spaag.glb",
		"size": 6.8, "yaw": 0.0, "box": Vector3(3.3, 3.4, 6.8),
		"hp": 280.0, "points": 580, "tint": Color(0.95, 0.96, 0.92)},
	"recon_uav": {"kind": Kind.SHAHED, "path": "res://Assets/vehicles/enemy_recon_uav.glb",
		"size": 5.40, "yaw": 0.0, "box": Vector3(5.4, 1.25, 3.4),
		"hp": 70.0, "points": 360, "tint": Color(0.96, 0.98, 1.0)},
	"ew_truck": {"kind": Kind.TRUCK, "path": "res://Assets/vehicles/enemy_ew_truck.glb",
		"size": 9.36, "yaw": 0.0, "box": Vector3(3.24, 4.10, 9.36),
		"hp": 250.0, "points": 620, "tint": Color(0.84, 0.88, 0.80),
		"keep_authored_colors": true},
}
const MLRS_SALVO_INTERVAL := 9.0
const MLRS_ROCKETS := 6
const RECON_ORBIT_RADIUS := 140.0
const RECON_ORBIT_SPEED := 26.0
const TracerScript = preload("res://combat/tracer.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const EnemyMarkingsScript = preload("res://combat/enemy_markings.gd")
const HitFxScript = preload("res://combat/hit_fx.gd")
const DestructionFxScript = preload("res://combat/destruction_fx.gd")
const VehicleWreck = preload("res://combat/vehicle_wreck.gd")
const TerrainQueryScript = preload("res://scripts/util/terrain_height_query.gd")
const ArmorHitboxScript = preload("res://combat/armor_hitbox.gd")
const BattlefieldDirectorScript = preload("res://combat/battlefield_director.gd")
const GroundRoutePlannerScript = preload("res://scripts/util/ground_route_planner.gd")

@export var fire_range := 78.0
@export var tracer_damage := 6.0
@export var fire_interval := 1.15
@export var tracer_speed := 120.0

@export var kind: int = Kind.TANK
## Optional model variant key from VARIANTS ("" = default model for `kind`).
@export var variant: String = ""
@export var max_health := 320.0
@export var points := 300
@export var move_speed := 9.0
@export var hostile := false
@export var track_drone := false
@export var cruise_height := 45.0
@export var meander_amplitude := 0.0
@export var halt_interval := 0.0
@export var halt_duration := 4.0
@export var downwash_radius := 18.0
@export var downwash_strength := 8.0
## Chaos battle: fight another AI unit instead of the player drone.
@export var ai_vs_ai := false
@export var ai_team := 0
var ai_target: Node3D = null

var health := 0.0
var is_destroyed := false
var _stuck_time := 0.0
var _reverse_left := 0.0
var _retreating := false
## Generic route watchdog.  Any ground unit that should be driving but has not
## actually displaced for a few seconds gets its stale flags cleared and its
## route advanced; repeated failures nudge it past a dead nav segment.  This
## covers every map/mode without special-casing individual missions.
var _watchdog_anchor := Vector3.ZERO
var _watchdog_stall := 0.0
var _watchdog_recoveries := 0
var _wp_best_dist := 1.0e9
var _wp_no_progress_time := 0.0
var _orbit_anchor := Vector3.ZERO
var _orbit_time := 0.0
var _orbit_max_r := 0.0
var _orbit_avoids := 0
var _detour_waypoints: PackedVector3Array = PackedVector3Array()
var _replan_cd := 0.0
var _replan_strikes := 0
var _retreat_blocked_cd := 0.0
var _corridor_direct_clear := 1.0
var _orbit_phase := 0.0
var _last_obstacle_normal := Vector3.ZERO
## Escort convoys can be pinned by a nav dead end.  This flag makes the truck
## ignore the look-ahead blocker and run directly for the final checkpoint.
var _escort_goal_seek := false
var _shahed_phase := ShahedPhase.PATROL
var _shahed_phase_timer := 0.0
var _shahed_attack_cooldown := 0.0
var _shahed_dive_yaw := 0.0
var _shahed_dive_start_position := Vector3.ZERO
var _shahed_recovery_yaw := 0.0
var _shahed_attack_resolved := false

var _waypoints: PackedVector3Array = PackedVector3Array()
var _wp_index := 0
var _wheels: Array[Node3D] = []
var _front_wheels: Array[Node3D] = []
var _wheel_radius := 0.52
var _base_scale := Vector3.ONE
var _steer_angle := 0.0
var _turret: Node3D = null
var _barrel: Node3D = null
var _barrel_rest_z := 0.0
var _barrel_recoil := 0.0
var _radar: Node3D = null
var _radar_spin := 1.4
var _mlrs_cd := 4.0
var _mlrs_remaining := 0
var _mlrs_muzzle: Node3D
const TANK_BARREL_LENGTH := 5.68
static var _hull_meshes: Dictionary[Mesh, Mesh] = {}
var _recon_center := Vector3.ZERO
var _recon_dir := 1.0
var _recon_ready := false
var _rotor: Node3D = null
var _tail_rotor: Node3D = null
var _pusher: MeshInstance3D
static var _shahed_meshes: Array[ArrayMesh] = []
var _drone: Node3D = null
var _vehicle_model: Node3D = null
var _barrel_hit: CollisionShape3D
const FieldVisuals := preload("res://combat/field_visuals.gd")
const FieldEffect := preload("res://combat/field_effect.gd")
const Breakage := preload("res://combat/field_breakage.gd")
var _field_level: Node
var _visuals: FieldVisuals
var _front: Breakage
var _damage_fx: Node3D
var _trail_fx: Node3D
var _sweep: RayCast3D
var _fall_time := 0.0
var _travel := 0.0
var _rest_height := 0.0
var _scan_phase := 0.0
var _flight_velocity := Vector3.ZERO
var _lod_proxy: Node3D = null
var _lod_tick := 0.0
var _visual_lod := 0
var _lod0_extras: Array[Node3D] = []
var _lod_last_cam_id := 0
var _lod_last_fov := -1.0
var _lod_last_cam_pos := Vector3(1e9, 1e9, 1e9)
## Low-end presets tick distant vehicles at half rate.
var _ai_low := false
var _ai_tick := 0
var _ai_accum := 0.0
## Distance-aware LOS cadence + cached group scans (Wave B3 performance pass).
var _player_dist := 1e9
var _los_to_drone := false
var _los_cache_timer := 0.0
var _group_cache: Dictionary = {}
var _group_cache_timer := 0.0
var _corridor_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _path_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _ground_sample_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _shared_excl: Array[RID] = []
var _shared_excl_at_ms := -1000
var _sample_excl: Array[RID] = []
var _sample_excl_at_ms := -1000
var _path_origins: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _corridor_lat := [0.0, 0.0, 0.0]
var _ground := 0.0
var _ground_normal := Vector3.UP
var _prev_speed := 0.0
var _yaw_vel := 0.0
var _susp_pitch := 0.0
var _susp_roll := 0.0
var _damage_speed_mult := 1.0
var _smoke_started := false
var _fire_started := false
var _avoid_yaw := 0.0
var _avoid_side := 0.0
var _avoid_hold := 0.0
var _avoid_smooth_yaw := 0.0
var _retreat_step := 0.0
## Persistent water detour: without it a ground unit turns back toward its
## waypoint on the very next tick and oscillates on the pond edge forever.
var _water_detour_left := 0.0
var _water_detour_yaw := 0.0
var _smooth_accel := 0.0
var _dyn_pitch := 0.0
var _dyn_roll := 0.0
var _susp_bump_phase := 0.0
## Predictive corridor steering.  The old whisker rays only saw 2-3 m ahead,
## so vehicles reacted when they were already touching an obstacle and the
## watchdogs had to teleport them out.  These fields cache a look-ahead of
## several tens of metres, refreshed a few times per second.
var _corridor_yaw := 0.0
var _corridor_speed := 1.0
var _corridor_cd := 0.0
var _corridor_box: BoxShape3D = BoxShape3D.new()
var _flash_mesh: Array[MeshInstance3D] = []
var _flash_material: StandardMaterial3D = null
var _flash_token := 0
## Aerial wrecks fall out of the sky instead of freezing where they were hit.
var _crash_falling := false
var _crash_vel := Vector3.ZERO
var _crash_ground_y := 0.0
var _crash_spin := 0.0
var _crash_roll := 0.0
var _crash_pitch := 0.0
var _crash_trail_cd := 0.0
var _crash_smoke: GPUParticles3D = null
var _crash_fire: GPUParticles3D = null
var _fire_cd := 1.0
var _burst_index := 0
var _launch_side := -1.0
var _cookoff_smoke: GPUParticles3D = null
var _armor_hitbox: ArmorHitboxScript = null
var _smoke_charges: int = 2
var _smoke_cd: float = 0.0
const CaptureNet := preload("res://combat/capture_net.gd")
var _net_cooldown := 1.0
var _ew_jammer_id: String = ""
var _radar_report_cd: float = 0.0


func _exit_tree() -> void:
	_unregister_mobile_ew()
	if _engine_player != null and is_instance_valid(_engine_player):
		_engine_player.stop()
	if _track_player != null and is_instance_valid(_track_player):
		_track_player.stop()
	if _wheel_player != null and is_instance_valid(_wheel_player):
		_wheel_player.stop()
	if _cookoff_smoke != null and is_instance_valid(_cookoff_smoke):
		_cookoff_smoke.emitting = false
	_clear_flash_overlay()


func _route_last_sfx_bus(parent: Node, bus_name: StringName) -> void:
	if parent == null or not is_instance_valid(parent) or parent.get_child_count() <= 0:
		return
	var node := parent.get_child(parent.get_child_count() - 1)
	if node is AudioStreamPlayer3D or node is AudioStreamPlayer:
		node.set("bus", bus_name)
var _engaging := false
var _muzzle_height := 1.8
var _half_len := 3.0
var _step := 0.0
var _weave_phase := 0.0
var _halt_cd := 0.0
var _halt_left := 0.0
var _engine_player: AudioStreamPlayer3D = null
var _track_player: AudioStreamPlayer3D = null
var _wheel_player: AudioStreamPlayer3D = null
var _downwash_sfx_cd := 0.0
var _engine_speed := 0.0
var _base_engine_pitch := 1.0
## Audio-only acceleration tracking. The physics suspension uses `_prev_speed`,
## so the audio layer keeps its own sample to avoid fighting over that value.
var _audio_prev_speed := 0.0
var _accel_rev := 0.0
var _brake_cd := 0.0
var _backfire_cd := 2.0
var _servo_cd := 0.6
var _turn_rate := 1.8
## Weak spots: a hit close to the engine deck or the ammunition rack does
## extra damage and awards bonus score the first time each module is hit.
var _weak_spots: Array[Dictionary] = []
var _weak_hits: Dictionary = {}
var _bonus_points := 0
var _last_hit_fx_ms := 0
var _dust: CPUParticles3D = null
static var _dust_quad: QuadMesh = null
var _track_mats: Array[StandardMaterial3D] = []
const STEEL_TEXTURE := preload("res://Assets/vehicles/fleet_steel.png")
const TRACK_TEXTURE := preload("res://Assets/vehicles/field_track.png")
const WHEEL_TEXTURE := preload("res://Assets/vehicles/field_wheel.png")
static var _vehicle_normal: NoiseTexture2D = null
static var _vehicle_camo: NoiseTexture2D = null
static var _scene_cache: Dictionary = {}


static func _load_scene_cached(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	var packed := load(path) as PackedScene
	if packed != null:
		_scene_cache[path] = packed
	return packed


static func clear_static_caches() -> void:
	_scene_cache.clear()
	_hull_meshes.clear()
	_shahed_meshes.clear()
	VehicleWreck.clear_cache()


func _ready() -> void:
	_configure_stats_by_kind()
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			tracer_damage *= 0.65
			fire_range *= 0.80
			fire_interval *= 1.35
		Global.Difficulty.ACE:
			tracer_damage *= 1.35
			fire_range *= 1.20
			fire_interval *= 0.80
	health = max_health
	add_to_group("combat_target")
	add_to_group("vehicle")
	if _is_air():
		add_to_group("air_target")
	collision_layer = 1
	collision_mask = 1
	sync_to_physics = false
	_field_level = FieldVisuals.level_for(self)
	_build_body()
	if _field_level:
		FieldEffect.prepare(_field_level)
		_visuals = FieldVisuals.new()
		_visuals.attach(self, maxf(6.0, _half_len * 1.3))
		if _vehicle_model:
			_rest_height = _vehicle_model.position.y
		if kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM] or variant in ["mlrs", "ural"]:
			_front = Breakage.new()
			_front.mount(self, _variant_get("box", MODEL_BOX[kind]))
	if not _is_air() and _vehicle_model:
		var footprint: Vector3 = _variant_get("box", MODEL_BOX[kind])
		# The tank bounds include the barrel. Centre the shadow on the tracks.
		if kind == Kind.TANK:
			footprint.z = 6.72
		FieldVisuals.hull_shadow(self, footprint, 1.32 if kind == Kind.TANK else 0.0)
	_setup_weak_spots()
	_setup_armor_hitbox_and_ew()
	if not hostile:
		var beacon := MeshInstance3D.new()
		beacon.name = "FriendlyConvoyBeacon"
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.08
		b_cyl.bottom_radius = 0.45
		b_cyl.height = 3.2
		beacon.mesh = b_cyl
		beacon.position = Vector3(0.0, 3.2, 0.0)
		var b_mat := StandardMaterial3D.new()
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.albedo_color = Color(0.22, 0.98, 0.52, 0.55)
		beacon.material_override = b_mat
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beacon)
	# Scale the complete mobile target hierarchy (visuals, procedural details,
	# and CollisionShape3D) as one unit.  The PC model and collider stay at 1:1.
	var total_scale := GLOBAL_VEHICLE_SCALE * (MOBILE_TARGET_SCALE if _is_mobile_target_platform() else 1.0)
	scale *= Vector3.ONE * total_scale
	_base_scale = scale
	_half_len *= total_scale
	_muzzle_height *= total_scale
	_wheel_radius *= total_scale
	if _field_level and _vehicle_model != null and is_instance_valid(_vehicle_model):
		var hull_box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3.ONE))
		FieldVisuals.update_hull_y(_vehicle_model, 0.0 if _is_air() else hull_box.y)
	_collect_lod0_extras()
	_setup_engine_audio()
	if halt_interval > 0.0:
		_halt_cd = randf_range(halt_interval * 0.4, halt_interval)
	_weave_phase = randf() * TAU
	var cur_scene := _find_level_scene()
	_drone = cur_scene.get_node_or_null("Drone") as Node3D if cur_scene != null else null
	_ai_low = QualityManager.get_active_level() == QualityManager.Level.LOW


func _configure_stats_by_kind() -> void:
	match kind:
		Kind.TANK:
			max_health = 420.0
			points = 450
			fire_range = 125.0
			fire_interval = 2.8
			tracer_damage = 14.0
			tracer_speed = 145.0
			_turn_rate = 1.35
		Kind.BMP:
			max_health = 280.0
			points = 350
			fire_range = 120.0
			fire_interval = 0.55
			tracer_damage = 5.5
			tracer_speed = 135.0
			_turn_rate = 2.2
		Kind.APC:
			max_health = 240.0
			points = 300
			fire_range = 110.0
			fire_interval = 0.75
			tracer_damage = 4.5
			tracer_speed = 125.0
			_turn_rate = 2.4
		Kind.TRUCK:
			max_health = 160.0
			points = 220
			fire_range = 75.0
			fire_interval = 1.4
			tracer_damage = 3.0
			tracer_speed = 110.0
			_turn_rate = 2.8
		Kind.SAM:
			max_health = 320.0
			points = 550
			fire_range = 150.0
			fire_interval = 2.0
			tracer_damage = 18.0
			tracer_speed = 96.0
			_turn_rate = 1.5
		Kind.HELI:
			max_health = 360.0
			points = 600
			fire_range = 140.0
			# Keep the former ~6 HP/s ceiling, with time to dodge between launches.
			fire_interval = 2.4
			tracer_damage = 14.0
			tracer_speed = 72.0
			_turn_rate = 1.9
		Kind.SHAHED:
			max_health = 90.0
			points = 500
			fire_range = 0.0
			_turn_rate = 1.9
	if _variant_has("hp"):
		max_health = float(_variant_get("hp", max_health))
		points = int(_variant_get("points", points))
		if variant == "mtsm":
			fire_range = 70.0
			tracer_damage = 2.5
		elif variant == "oreshnik":
			fire_range = 135.0
			fire_interval = 2.6
			tracer_damage = 24.0
			tracer_speed = 86.0
			_turn_rate = 1.0
		elif variant == "mlrs":
			fire_range = 225.0
			tracer_speed = 92.0
			tracer_damage = 10.0
			points = 520
		elif variant == "spaag":
			fire_range = 145.0
			fire_interval = 0.28
			tracer_damage = 3.2
			tracer_speed = 165.0
			_turn_rate = 1.65
			points = 580
			_radar_spin = 2.2
		elif variant == "recon_uav":
			fire_range = 0.0
			points = 360
			move_speed = RECON_ORBIT_SPEED
			cruise_height = randf_range(65.0, 95.0)


func _variant_has(key: String) -> bool:
	return variant != "" and VARIANTS.has(variant) and (VARIANTS[variant] as Dictionary).has(key)


func _variant_get(key: String, fallback: Variant) -> Variant:
	if _variant_has(key):
		return (VARIANTS[variant] as Dictionary)[key]
	return fallback


func _model_box() -> Vector3:
	var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.0, 1.7, 6.0)))
	var total_scale := GLOBAL_VEHICLE_SCALE * (MOBILE_TARGET_SCALE if _is_mobile_target_platform() else 1.0)
	return box * total_scale


func _is_mobile_target_platform() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")


# ------------------------------------------------------------------ build
func _mat(color: Color, roughness := 0.7, metallic := 0.0, emission := Color(0, 0, 0)) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission != Color(0, 0, 0):
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 2.5
	return material


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: StandardMaterial3D,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	mesh.rotation = rot
	mesh.material_override = material
	parent.add_child(mesh)
	_flash_mesh.append(mesh)
	return mesh


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3,
		material: StandardMaterial3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 8 if radius < 0.05 else 12
	cyl.rings = 0
	mesh.mesh = cyl
	mesh.position = pos
	mesh.rotation = rot
	mesh.material_override = material
	parent.add_child(mesh)
	_flash_mesh.append(mesh)
	return mesh


func _build_body() -> void:
	if _variant_has("path") and ResourceLoader.exists(String(_variant_get("path", ""))):
		if _build_from_model(String(_variant_get("path", "")), float(_variant_get("size", 7.0))):
			if variant == "mlrs":
				_mlrs_muzzle = _vehicle_model.find_child("MuzzlePoint", true, false) as Node3D
			elif variant in ["spaag", "ew_truck"]:
				_radar = _vehicle_model.find_child("RadarDish", true, false) as Node3D
			elif kind == Kind.SAM and variant != "oreshnik":
				_attach_sam_radar_turret()
			return
	if MODEL_PATHS.has(kind):
		var path: String = MODEL_PATHS[kind]
		# The original Apache has 46 separate material-bearing mesh objects.
		# Use a mobile-only joined-by-material export (rotor pieces remain
		# separate) to cut scene-node traversal and draw submission; PC retains
		# its original authored asset.
		if kind == Kind.HELI and (OS.get_name() == "iOS" or OS.has_feature("mobile") \
				or OS.has_environment("MOBILE_UI")) \
				and ResourceLoader.exists(MOBILE_HELI_MODEL):
			path = MOBILE_HELI_MODEL
		if ResourceLoader.exists(path) and _build_from_model(path, float(MODEL_SIZE.get(kind, 7.0))):
			if kind == Kind.SAM:
				_attach_sam_radar_turret()
			return
	var hull := _mat(Color(0.20, 0.24, 0.16), 0.75)
	var dark := _mat(Color(0.07, 0.075, 0.08), 0.6)
	var metal := _mat(Color(0.16, 0.17, 0.19), 0.4, 0.7)
	var glass := _mat(Color(0.05, 0.09, 0.12), 0.2, 0.3)
	var light := _mat(Color(1.0, 0.9, 0.6), 0.3, 0.0, Color(1.0, 0.85, 0.5))
	_build_fallback_hull(hull, dark, metal, glass, light)


func _attach_sam_radar_turret() -> void:
	var hull := _mat(Color(0.86, 0.89, 0.81), 0.75)
	var metal := _mat(Color(0.42, 0.46, 0.42), 0.4, 0.7)
	hull.albedo_texture = FieldVisuals.ARMOR_PAINT
	hull.uv1_scale = Vector3(3, 2, 1)
	metal.albedo_texture = STEEL_TEXTURE
	_turret = Node3D.new()
	_turret.position = Vector3(0.0, 2.35, 0.2)
	add_child(_turret)
	_box(_turret, Vector3(1.5, 0.65, 1.8), Vector3(0, 0.32, 0), hull)
	for side in [-0.55, 0.55]:
		_cyl(_turret, 0.18, 2.4, Vector3(side, 0.78, -0.35), metal, Vector3(deg_to_rad(62.0), 0, 0))
		_cyl(_turret, 0.18, 2.4, Vector3(side, 1.12, -0.35), metal, Vector3(deg_to_rad(62.0), 0, 0))
	_radar = Node3D.new()
	_radar.position = Vector3(0, 1.35, 0.45)
	_turret.add_child(_radar)
	# Collapsible phased-dipole EW/SAM radar mast & curved array silhouette
	_cyl(_radar, 0.08, 1.35, Vector3(0, 0.55, 0), metal)
	_box(_radar, Vector3(1.95, 0.62, 0.14), Vector3(0, 0.42, 0), metal)
	for dx in [-0.72, -0.24, 0.24, 0.72]:
		_cyl(_radar, 0.025, 0.88, Vector3(dx, 0.82, -0.06), metal)
		_box(_radar, Vector3(0.28, 0.05, 0.22), Vector3(dx, 1.18, -0.06), hull)
	_box(_radar, Vector3(2.15, 0.07, 0.08), Vector3(0, 1.05, -0.08), metal)


func _setup_armor_hitbox_and_ew() -> void:
	var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.0, 2.2, 6.0)))
	# Only activate physical cope-cage zone when the authored GLB supplies a real
	# CopeCage mesh node (never bolt primitive boxes onto authored armor GLBs).
	var authored_cage: Node3D = _vehicle_model.find_child("CopeCage", true, false) as Node3D \
			if (_vehicle_model != null and is_instance_valid(_vehicle_model)) else null
	var equip_cage := authored_cage != null
	_armor_hitbox = ArmorHitboxScript.new()
	_armor_hitbox.configure(kind, box, equip_cage)
	if authored_cage != null:
		_armor_hitbox.bind_authored_cope_cage(authored_cage)
	if kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM]:
		_smoke_charges = 2 if kind == Kind.TANK else 1
	else:
		_smoke_charges = 0
	if variant == "ew_truck" and hostile:
		add_to_group("mobile_ew_vehicle")
		_ew_jammer_id = "mobile_ew_%d" % get_instance_id()
		_sync_mobile_ew()


func _sync_mobile_ew() -> void:
	if not hostile or is_destroyed or (_armor_hitbox != null and _armor_hitbox.optics_destroyed):
		_unregister_mobile_ew()
		return
	if _ew_jammer_id.is_empty():
		return
	var tree := get_tree()
	if tree == null:
		return
	var reb := tree.get_first_node_in_group("reb_system")
	if reb != null and reb.has_method("register_dynamic_jammer"):
		reb.call("register_dynamic_jammer", _ew_jammer_id, self, 205.0, 0.90, false, 0.0, 360.0)


func _unregister_mobile_ew() -> void:
	if _ew_jammer_id.is_empty():
		return
	var tree := get_tree()
	if tree != null:
		var reb := tree.get_first_node_in_group("reb_system")
		if reb != null and reb.has_method("unregister_dynamic_jammer"):
			reb.call("unregister_dynamic_jammer", _ew_jammer_id)
	_ew_jammer_id = ""


func get_armor_hitbox() -> ArmorHitboxScript:
	return _armor_hitbox


func try_deploy_smoke_screen() -> bool:
	if is_destroyed or not hostile or _smoke_charges <= 0 or _smoke_cd > 0.0:
		return false
	if not (kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM]):
		return false
	var director := BattlefieldDirectorScript.find_in_tree(self)
	if director == null:
		return false
	_smoke_charges -= 1
	_smoke_cd = 16.0
	var fwd := -global_transform.basis.z
	director.deploy_smoke_screen(get_parent() as Node3D, global_position, fwd, 12.0, 14.0)
	return true


func _build_fallback_hull(hull: StandardMaterial3D, dark: StandardMaterial3D,
		metal: StandardMaterial3D, _glass: StandardMaterial3D, _light: StandardMaterial3D) -> void:
	# Strictly aligned along -Z (forward) if a GLB is ever missing.
	_box(self, Vector3(3.0, 1.4, 6.2), Vector3(0, 0.9, 0), hull)
	_turret = Node3D.new()
	_turret.position = Vector3(0, 1.8, 0)
	add_child(_turret)
	_box(_turret, Vector3(2.0, 0.7, 2.4), Vector3.ZERO, hull)
	_cyl(_turret, 0.12, 3.2, Vector3(0, 0.05, -2.2), metal, Vector3(PI * 0.5, 0, 0))
	_add_collider(Vector3(3.2, 2.4, 6.4), Vector3(0, 1.2, 0))


func _collect_local_visual_aabbs(node: Node, parent_xf: Transform3D,
		boxes: Array[AABB], dims: Array[float]) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is VisualInstance3D:
		var b: AABB = xf * (node as VisualInstance3D).get_aabb()
		boxes.append(b)
		dims.append(maxf(b.size.x, maxf(b.size.y, b.size.z)))
	for child in node.get_children():
		_collect_local_visual_aabbs(child, xf, boxes, dims)


func _local_model_bounds(model: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	var dims: Array[float] = []
	_collect_local_visual_aabbs(model, Transform3D.IDENTITY, boxes, dims)
	if boxes.is_empty():
		return AABB()
	var sorted := dims.duplicate()
	sorted.sort()
	var median: float = float(sorted[sorted.size() / 2])
	var limit := maxf(median * 6.0, 0.0001)
	var result := AABB()
	var first := true
	for b in boxes:
		var d := maxf(b.size.x, maxf(b.size.y, b.size.z))
		# The BMP's many small fittings make its hull exceed the median filter.
		# Keep the complete chassis when grounding and fitting the roof module.
		if d > limit and kind != Kind.BMP:
			continue
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result


func _normalise_model(model: Node3D, target_len: float) -> void:
	var box := _local_model_bounds(model)
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest <= 0.001:
		return
	model.scale = Vector3.ONE * (target_len / longest)


func _add_collider(size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	add_child(col)


## Width, bottom/top and front/rear in the grounded, normalized GLB frame.
## The parent supplies the same scale as the rendered model on mobile.
func _section(width: float, bottom: float, top: float, front: float, rear: float) -> void:
	_add_collider(Vector3(width, top - bottom, rear - front),
			Vector3(0, (bottom + top) * 0.5, (front + rear) * 0.5))


func _build_contact_shapes(size: Vector3) -> void:
	# Keep empty space above hoods, beside turrets and below rotors flyable.
	# A handful of primitives avoids triangle mesh collision on iPhone.
	match variant:
		"ural", "ew_truck":
			_section(2.86, 0.12, 2.17, -4.68, -2.5)
			_section(2.94, 0.38, 3.08, -2.5, -0.85)
			_section(3.0, 0.18, 3.52, -0.85, 4.68)
			if variant == "ew_truck":
				_section(1.1, 3.52, 5.04, 2.1, 3.3)
			return
		"mlrs":
			_section(2.32, 0.10, 1.76, -3.7, 3.7)
			_section(2.32, 1.76, 2.5, -2.1, -0.16)
			_section(2.1, 1.76, 3.12, 0.0, 1.96)
			_section(2.1, 1.76, 2.48, 1.96, 3.5)
			return
		"mtsm", "btr8", "spaag":
			var roof := 3.1 if variant == "mtsm" else (2.56 if variant == "btr8" else 1.95)
			_section(3.7 if variant != "spaag" else 3.32, 0.12, roof, -size.z * 0.5, size.z * 0.5)
			if variant == "mtsm":
				_section(3.64, roof, 3.5, -0.85, 4.63)
			else:
				_section(2.25, roof, 3.56, -1.16, 1.89)
			return
		"oreshnik":
			_section(2.94, 0.14, 2.42, -5.85, 5.82)
			_section(1.25, 1.32, 2.53, 5.82, 6.58)
			return
		"cruise_missile", "recon_uav":
			var mid := 1.15 if variant == "cruise_missile" else 0.39
			_section(0.78, mid - 0.34, mid + 0.34, -size.z * 0.5, size.z * 0.5)
			_section(size.x, mid - 0.09, mid + 0.09, -0.3, 1.53 if mid > 1.0 else 0.54)
			return
	match kind:
		Kind.HELI:
			_section(3.32, 1.02, 4.11, -1.28, 2.64)
			_section(1.76, 1.15, 4.46, -3.55, -1.28)
			_section(1.38, 1.33, 3.65, -6.8, -3.55)
			_section(1.0, 1.97, 3.12, -7.72, -6.8)
			_section(7.04, 1.07, 2.43, -2.22, 0.23)
			_section(1.24, 0.99, 2.67, 2.64, 3.65)
			_section(0.82, 0.98, 2.16, 3.65, 8.07)
			_section(0.9, 0.81, 4.26, 8.07, 9.72)
			_section(3.87, 1.06, 1.66, 8.6, 9.65)
			_section(1.13, 4.1, 5.61, -2.04, -0.74)
			var disc := CylinderShape3D.new()
			disc.radius = 8.3
			disc.height = 0.14
			var rotor_hit := CollisionShape3D.new()
			rotor_hit.shape = disc
			rotor_hit.position = Vector3(0, 5.17, -1.4)
			add_child(rotor_hit)
		Kind.TANK:
			_section(3.82, 0.06, 1.52, -2.48, 5.46)
			_section(3.35, 1.52, 3.36, -0.94, 4.01)
		Kind.TRUCK:
			_section(2.78, 0.1, 1.81, -3.36, 3.29)
			_section(2.68, 1.81, 2.61, -1.63, 2.98)
		Kind.BMP:
			_section(4.02, 0.11, 1.96, -4.02, 4.2)
			_section(3.56, 1.96, 3.76, -0.89, 3.72)
		Kind.APC, Kind.SAM:
			_section(4.0, 0.15, 2.63, -4.3, 4.83)
			_section(3.19 if kind == Kind.APC else 2.15, 2.63,
					4.35 if kind == Kind.APC else 3.48, -2.23, 1.89)
		Kind.SHAHED:
			_section(0.75, 0.26, 0.94, -3.1, 3.1)
			for i in 4:
				_section(1.65 + i * 1.4, 0.42, 0.79, -1.42 + i, -0.42 + i)
		_:
			_add_collider(size, Vector3.UP * size.y * 0.5)


# ------------------------------------------------------------------ model
func _attach_cage(model: Node3D, target: float) -> void:
	if not CAGE_MODULES.has(kind) or model.find_child("CopeCage", true, false) != null:
		return
	var module: Dictionary = CAGE_MODULES[kind]
	var packed := _load_scene_cached(module.path)
	if packed == null:
		return
	var cage := packed.instantiate() as Node3D
	# Undo the source GLB's scale, yaw and pivot correction. Keeping the cage
	# under Model lets suspension and LOD visibility follow the same transform.
	var factor := target / float(module.length)
	cage.transform = model.transform.affine_inverse() * Transform3D(
			Basis.IDENTITY.scaled(Vector3.ONE * factor), Vector3.ZERO)
	model.add_child(cage)


func _build_from_model(path: String, target: float) -> bool:
	var packed := _load_scene_cached(path)
	if packed == null:
		return false
	var model := packed.instantiate() as Node3D
	if model == null:
		return false
	model.name = "Model"
	model.set_meta("source_glb", path)
	add_child(model)
	model.rotation = Vector3(float(MODEL_PITCH.get(kind, 0.0)),
			float(_variant_get("yaw", MODEL_YAW.get(kind, 0.0))), 0.0)
	model.position = Vector3.ZERO
	_normalise_model(model, target)
	var bounds := _local_model_bounds(model)
	var center := bounds.get_center()
	# Center X and Z on the Vehicle local origin and place lowest vertex (wheels/tracks) on local Y = 0,
	# independent of whether Vehicle.global_position / rotation is set before or after add_child().
	model.position += Vector3(-center.x, -bounds.position.y, -center.z)
	model.position += MODEL_OFFSET.get(kind, Vector3.ZERO)
	model.force_update_transform()

	_prepare_single_gun(model)
	if kind == Kind.SHAHED and path == MODEL_PATHS[Kind.SHAHED]:
		_setup_shahed_propeller(model)
	_apply_vehicle_style(model)
	_add_vehicle_detail()
	_bind_variant_turret(model)

	var box := _local_model_bounds(model)
	var size: Vector3 = _variant_get("box", MODEL_BOX.get(kind, box.size))
	if size.length_squared() < 0.01:
		size = Vector3(target * 0.45, target * 0.32, target * 0.85)
	_vehicle_model = model
	if path == MODEL_PATHS.get(kind, ""):
		_attach_cage(model, target)
	if OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI"):
		_setup_mobile_lod_proxy(size)
	if variant == "" and (kind == Kind.APC or kind == Kind.TRUCK or kind == Kind.SAM):
		_setup_running_gear()
	_muzzle_height = clampf(size.y * 0.82, 1.4, 3.0)
	_half_len = maxf(size.z * 0.5, 2.0)

	_build_contact_shapes(size)
	if is_instance_valid(_barrel) and _barrel.name == &"BarrelPivot":
		_barrel_hit = CollisionShape3D.new()
		var tube := BoxShape3D.new()
		var width := 0.25 if kind == Kind.TANK else 0.12
		tube.size = Vector3(width, width, _barrel.to_local(_muzzle_world()).length())
		_barrel_hit.shape = tube
		add_child(_barrel_hit)
		_sync_barrel_shape()

	_collect_meshes(model, _flash_mesh)
	if kind == Kind.TANK or kind == Kind.BMP:
		_setup_track_belts()
	if kind != Kind.HELI and kind != Kind.SHAHED:
		_setup_dust()
	if kind == Kind.HELI:
		_setup_glb_rotors(model)
	VehicleWreck.prepare(model, size)
	if _pusher_prop != null:
		_add_prop_blur()
	var player := _find_animation_player(model)
	if player != null:
		var names := player.get_animation_list()
		if not names.is_empty():
			player.play(names[0])
	return true


## The Shahed GLB is one welded mesh: cut the pusher blades off its tail and
## hang them on a pivot so that they can turn.
func _setup_pusher_prop(model: Node3D) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() != 1:
		return
	var body := meshes[0] as MeshInstance3D
	if _pusher_split.is_empty():
		_pusher_split = _split_pusher_prop(body.mesh)
	if _pusher_split.is_empty():
		return
	body.mesh = _pusher_split[0]
	_pusher_prop = Node3D.new()
	_pusher_prop.name = "PusherProp"
	_pusher_prop.position = Vector3(SHAHED_PROP_HUB.x, 0.0, SHAHED_PROP_HUB.y)
	body.add_child(_pusher_prop)
	var blades := MeshInstance3D.new()
	blades.mesh = _pusher_split[1]
	blades.position = -_pusher_prop.position
	_pusher_prop.add_child(blades)


## Returns [airframe, blades], or nothing when the mesh has no separable tail.
static func _split_pusher_prop(source: Mesh) -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := source.get_aabb()
	var cut := box.end.y - box.size.y * SHAHED_PROP_DEPTH
	var airframe := PackedInt32Array()
	var blades := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if minf(vertices[a].y, minf(vertices[b].y, vertices[c].y)) > cut:
			blades.append_array([a, b, c])
		else:
			airframe.append_array([a, b, c])
	if airframe.is_empty() or blades.is_empty():
		return result
	for part in [airframe, blades]:
		arrays[Mesh.ARRAY_INDEX] = part
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, source.surface_get_material(0))
		result.append(mesh)
	return result


## A faint disc sells the speed of the blades. Added after styling and wreck
## preparation so that neither treats it as airframe.
func _add_prop_blur() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = SHAHED_PROP_RADIUS
	disc.bottom_radius = SHAHED_PROP_RADIUS
	disc.height = 0.001
	disc.radial_segments = 24
	disc.rings = 0
	disc.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.06, 0.06, 0.07, 0.17)
	disc.material = material
	var blur := MeshInstance3D.new()
	blur.mesh = disc
	# Mid-plane of the blades; the prop axis is the mesh's Y.
	blur.position.y = 0.931
	blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pusher_prop.add_child(blur)


## A far-field silhouette for the Mobile renderer.  Full authored models stay
## visible near the FPV camera; beyond that, one/two unshaded boxes preserve
## the vehicle read at a fraction of the material/draw-call cost.  Collision,
## targeting, weapon logic and damage continue on the original node/model.
func _setup_mobile_lod_proxy(size: Vector3) -> void:
	if _lod_proxy != null:
		_lod_proxy.queue_free()
	_lod_proxy = Node3D.new()
	_lod_proxy.name = "MobileLodProxy"
	_lod_proxy.visible = false
	add_child(_lod_proxy)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = _lod_proxy_color()
	mat.roughness = 1.0
	match kind:
		Kind.HELI:
			_add_lod_box(Vector3(size.x * 0.34, size.y * 0.34, size.z * 0.72),
					Vector3(0.0, size.y * 0.52, 0.0), mat)
			_add_lod_box(Vector3(size.x * 1.45, 0.035, 0.07),
					Vector3.ZERO + Vector3.UP * size.y * 0.82, mat)
			_add_lod_box(Vector3(0.05, 0.035, size.z * 0.55),
					Vector3(0.0, size.y * 0.88, size.z * 0.56), mat)
		Kind.SHAHED:
			_add_lod_box(Vector3(size.x * 0.22, size.y * 0.18, size.z),
					Vector3(0.0, size.y * 0.54, 0.0), mat)
			_add_lod_box(Vector3(size.x, size.y * 0.06, size.z * 0.28),
					Vector3(0.0, size.y * 0.50, 0.0), mat)
		_:
			_add_lod_box(Vector3(size.x * 0.84, size.y * 0.42, size.z * 0.90),
					Vector3(0.0, size.y * 0.40, 0.0), mat)
			_add_lod_box(Vector3(size.x * 0.45, size.y * 0.25, size.z * 0.35),
					Vector3(0.0, size.y * 0.72, 0.0), mat)
	_lod_proxy.visible = false


func _add_lod_box(box_size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lod_proxy.add_child(instance)


func _lod_proxy_color() -> Color:
	match variant:
		"cruise_missile": return Color(0.66, 0.69, 0.70)
		"mlrs": return Color(0.40, 0.46, 0.33)
		"spaag": return Color(0.36, 0.43, 0.30)
		"recon_uav": return Color(0.72, 0.75, 0.78)
	match kind:
		Kind.TANK: return Color(0.31, 0.39, 0.23)
		Kind.BMP: return Color(0.27, 0.34, 0.21)
		Kind.APC: return Color(0.43, 0.49, 0.34)
		Kind.TRUCK: return Color(0.55, 0.51, 0.38)
		Kind.SAM: return Color(0.35, 0.42, 0.28)
		Kind.HELI: return Color(0.32, 0.37, 0.25)
		Kind.SHAHED: return Color(0.50, 0.35, 0.18)
	return Color(0.38, 0.42, 0.32)


func _collect_lod0_extras() -> void:
	_lod0_extras.clear()
	for child in get_children():
		if not (child is Node3D):
			continue
		if child == _vehicle_model or child == _lod_proxy or child == _front \
				or child == _visuals or child == _dust:
			continue
		if child is CollisionShape3D or child is Area3D or child is RayCast3D \
				or child is AudioStreamPlayer3D or child is VisibleOnScreenNotifier3D \
				or child is CPUParticles3D or child is GPUParticles3D:
			continue
		if String(child.name) == "FriendlyConvoyBeacon":
			continue
		_lod0_extras.append(child as Node3D)


func _apply_visual_lod(next_lod: int) -> void:
	_visual_lod = next_lod
	var show_model := (next_lod == 0)
	if _vehicle_model != null and is_instance_valid(_vehicle_model):
		_vehicle_model.visible = show_model
	if _lod_proxy != null and is_instance_valid(_lod_proxy):
		_lod_proxy.visible = (next_lod == 1)
	for extra in _lod0_extras:
		if not is_instance_valid(extra):
			continue
		extra.visible = show_model
	if not show_model and _dust != null and is_instance_valid(_dust):
		_dust.emitting = false


func _update_mobile_lod(delta: float) -> void:
	if not (OS.has_feature("mobile") or OS.get_name() == "iOS" \
			or OS.has_environment("MOBILE_UI")):
		return
	if is_destroyed:
		if _visual_lod != 0 or (_lod_proxy != null and _lod_proxy.visible):
			_apply_visual_lod(0)
		return
	var cam := get_viewport().get_camera_3d()
	var viewer := cam.global_position if cam != null else \
			(_drone.global_position if _drone != null and is_instance_valid(_drone) else global_position)
	var cam_id := cam.get_instance_id() if cam != null else 0
	var cam_fov := cam.fov if cam != null else 80.0
	var immediate := (cam_id != _lod_last_cam_id) or absf(cam_fov - _lod_last_fov) > 0.5 \
			or viewer.distance_squared_to(_lod_last_cam_pos) > 25.0 or _visual_lod != 0
	_lod_tick -= delta
	if _lod_tick > 0.0 and not immediate:
		return
	_lod_tick = 0.20
	_lod_last_cam_id = cam_id
	_lod_last_fov = cam_fov
	_lod_last_cam_pos = viewer
	var dist := viewer.distance_to(global_position)
	var next_lod := 0
	if not OS.has_environment("TRAILER_FULL_LOD"):
		var zoom_mult := clampf(80.0 / maxf(cam_fov, 15.0), 1.0, 4.0)
		# Keep the real 3D vehicle visible across the entire active combat view
		# distance; only fall back to the clean LOD1 proxy beyond 1200 m (and
		# never fully hide active combat targets within camera far range).
		var d0 := 1200.0 * zoom_mult
		next_lod = 0 if dist < d0 else 1
	if next_lod == _visual_lod:
		return
	_apply_visual_lod(next_lod)


## Keep authored UVs and normal maps together. Only plain fallback surfaces
## need a generated triplanar material.
func _apply_vehicle_style(model: Node3D) -> void:
	# Authored variants with a deliberate high-contrast paint scheme (the
	# cruise missile must read against green terrain) keep their GLB materials.
	var authored: bool = _variant_get("keep_authored_colors", false)
	if not _field_level and authored and variant != "cruise_missile":
		return
	var tint := Color(0.80, 0.86, 0.70)
	match kind:
		Kind.TANK:
			tint = Color(0.66, 0.74, 0.52)
		Kind.BMP:
			tint = Color(0.31, 0.37, 0.22)
		Kind.APC:
			tint = Color(0.58, 0.65, 0.46)
		Kind.TRUCK:
			tint = Color(0.78, 0.74, 0.62)
		Kind.SAM:
			tint = Color(0.45, 0.51, 0.34)
	tint = _variant_get("tint", tint)
	if _field_level:
		var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3.ONE))
		FieldVisuals.finish_model(_field_level, model, Color.WHITE if _is_air() else tint.lerp(Color.WHITE, 0.34),
				0.0 if _is_air() else box.y)
		return
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var neg_det := mesh.global_transform.basis.determinant() < 0.0
		for s in range(mesh.mesh.get_surface_count()):
			var source := mesh.mesh.surface_get_material(s)
			var mat: StandardMaterial3D
			if source is StandardMaterial3D:
				mat = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				mat = StandardMaterial3D.new()
			if neg_det or (source is StandardMaterial3D and (source as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED):
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			if source != null and source.resource_name.begins_with("FleetSkin_"):
				mat.albedo_texture = FieldVisuals.FLEET_SKIN
				mesh.set_surface_override_material(s, mat)
				continue
			if authored:
				continue
			if source != null and source.resource_name.begins_with("FieldArmor_"):
				mat.albedo_texture = FieldVisuals.ARMOR_PAINT
			if mat.albedo_texture != null or mat.vertex_color_use_as_albedo or kind == Kind.BMP:
				if mat.albedo_texture != FieldVisuals.ARMOR_PAINT:
					mat.albedo_color *= Color.WHITE.lerp(tint, 0.25)
				if mat.roughness >= 0.1:
					mat.roughness = clampf(mat.roughness, 0.48, 0.91)
					mat.metallic = minf(mat.metallic, 0.65 if mat.metallic_texture else 0.28)
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				mesh.set_surface_override_material(s, mat)
				continue
			if mat.albedo_color.v < 0.13:
				# Tracks, tyres, grilles and vision blocks stay dark.
				mat.albedo_color = Color(0.055, 0.06, 0.055)
			else:
				mat.albedo_texture = _vehicle_camo_texture()
				mat.albedo_color = tint
			mat.roughness = clampf(maxf(mat.roughness, 0.62), 0.62, 0.94)
			mat.metallic = maxf(mat.metallic, 0.08)
			mat.normal_enabled = true
			mat.normal_texture = _vehicle_normal_texture()
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mesh.set_surface_override_material(s, mat)


static func _vehicle_normal_texture() -> NoiseTexture2D:
	if _vehicle_normal != null:
		return _vehicle_normal
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.055
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.55
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 1.8
	tex.noise = noise
	_vehicle_normal = tex
	return tex


static func _vehicle_camo_texture() -> NoiseTexture2D:
	if _vehicle_camo != null:
		return _vehicle_camo
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.38, 0.62, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.16, 0.19, 0.11), Color(0.27, 0.31, 0.18),
		Color(0.36, 0.37, 0.23), Color(0.22, 0.25, 0.15),
		Color(0.45, 0.43, 0.31),
	])
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = grad
	_vehicle_camo = tex
	return tex


func _setup_track_belts() -> void:
	# The T-72 GLB is centered on the muzzle-to-rear span, not the contact patch.
	# Keep the animated belt inside the straight section of each track.
	var length := 4.94 if kind == Kind.TANK else 4.65
	var center := Vector3(0.01, 0.08, 1.32) if kind == Kind.TANK else Vector3(0.10, 0.08, 0.26)
	var half_span := 1.58 if kind == Kind.TANK else 1.65
	var width := 0.56 if kind == Kind.TANK else 0.38
	for side in [-1.0, 1.0]:
		var belt := MeshInstance3D.new()
		belt.name = "TrackBelt_%s" % ("L" if side < 0 else "R")
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, 0.155, length)
		belt.mesh = mesh
		belt.position = center + Vector3.RIGHT * side * half_span
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TRACK_TEXTURE
		mat.albedo_color = Color(0.84, 0.83, 0.81)
		mat.roughness = 0.92
		mat.metallic = 0.35
		mat.uv1_scale = Vector3(length * 2.1, 1.0, 1.0)
		mat.uv1_offset = Vector3(0, 0, 0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		belt.material_override = mat
		belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(belt)
		_track_mats.append(mat)
		_flash_mesh.append(belt)


func _setup_running_gear() -> void:
	# Axle centres in the normalized GLB frame. Both cylinder caps use the
	# lower half of the atlas. Keep each cap just outside the static tyre.
	var truck := kind == Kind.TRUCK
	var radius := 0.73 if truck else 0.82
	var width := 0.47 if truck else 0.50
	var half_x := 1.20 if truck else 1.81
	var axles := [-2.34, 1.73] if truck else [-2.64, -0.88, 1.42, 3.19]
	_wheel_radius = radius
	for side in [-1.0, 1.0]:
		for axle in axles:
			_add_wheel(Vector3(side * half_x, radius, axle), radius, width, axle < -0.05)


func _add_wheel(pos: Vector3, radius: float, width: float, is_front: bool = false) -> void:
	var pivot := Node3D.new()
	pivot.name = "WheelPivot"
	pivot.position = pos
	add_child(pivot)
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = width
	cyl.radial_segments = 18
	cyl.rings = 1
	mesh.mesh = cyl
	# Cylinder axis is +Y; rotate it onto the axle (+X).
	mesh.rotation.z = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = WHEEL_TEXTURE
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.86
	mat.metallic = 0.16
	mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pivot.add_child(mesh)
	_wheels.append(pivot)
	if is_front:
		_front_wheels.append(pivot)
	_flash_mesh.append(mesh)


func _setup_dust() -> void:
	if _dust_quad == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(1.45, 1.45)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.vertex_color_use_as_albedo = true
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		grad.colors = PackedColorArray([
			Color(0.56, 0.48, 0.34, 0.46),
			Color(0.50, 0.44, 0.32, 0.24),
			Color(0.46, 0.40, 0.30, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		mat.albedo_texture = tex
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		quad.material = mat
		_dust_quad = quad

	var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.2, 2.0, 6.2)))
	_dust = CPUParticles3D.new()
	_dust.name = "DustTrail"
	_dust.amount = 14 if _is_mobile_target_platform() else 22
	_dust.lifetime = 1.45
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(box.x * 0.42, 0.18, box.z * 0.20)
	_dust.position = Vector3(0.0, 0.28, box.z * 0.34)
	_dust.direction = Vector3(0.0, 0.38, 1.0)
	_dust.spread = 34.0
	_dust.initial_velocity_min = 1.4
	_dust.initial_velocity_max = 3.6
	_dust.gravity = Vector3(0.0, 0.35, 0.0)
	_dust.scale_amount_min = 0.55
	_dust.scale_amount_max = 1.65
	_dust.emitting = false
	_dust.mesh = _dust_quad
	_dust.color_ramp = preload("res://scripts/util/particle_profiles.gd").fade().gradient
	_dust.scale_amount_curve = preload("res://scripts/util/particle_profiles.gd").expansion().curve
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)


## Clip only the baked tubes in the normalized GLBs. Keep the imported
## resource intact and reuse the same geometry on every subsequent spawn.
func _prepare_single_gun(model: Node3D) -> void:
	var cut: AABB
	if variant == "spaag":
		cut = AABB(Vector3(-0.68, 2.27, -3.6), Vector3(1.36, 0.7, 1.56))
	elif variant != "":
		return
	elif kind == Kind.TANK:
		cut = AABB(Vector3(-0.19, 1.69, -5.8), Vector3(0.38, 0.48, 5.99))
	elif kind == Kind.BMP:
		cut = AABB(Vector3(-0.08, 2.4, -2.9), Vector3(0.36, 0.27, 0.59))
	elif kind in [Kind.APC, Kind.SAM]:
		cut = AABB(Vector3(-0.18, 2.83, -5.1), Vector3(0.42, 0.26, 1.96))
	else:
		return
	var inv := global_transform.affine_inverse()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var src := part.mesh
		if src == null or src.get_surface_count() != 1:
			continue
		var xf := inv * part.global_transform
		if not (xf * src.get_aabb()).intersects(cut):
			continue
		if not _hull_meshes.has(src):
			_hull_meshes[src] = _remove_baked_tube(src, xf, cut)
		if _hull_meshes[src] == null:
			part.hide()
		else:
			part.mesh = _hull_meshes[src]


static func _remove_baked_tube(src: Mesh, xf: Transform3D, cut: AABB) -> Mesh:
	var arrays := src.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inside := PackedByteArray()
	inside.resize(vertices.size())
	for i in vertices.size():
		inside[i] = int(cut.has_point(xf * vertices[i]))
	if not inside.has(1):
		return src
	var hull := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if inside[indices[i]] or inside[indices[i + 1]] or inside[indices[i + 2]]:
			continue
		hull.append(indices[i])
		hull.append(indices[i + 1])
		hull.append(indices[i + 2])
	if hull.is_empty():
		return null
	arrays[Mesh.ARRAY_INDEX] = hull
	var mesh := ArrayMesh.new()
	# Preserve custom attribute encodings (BTR models include extra UV data).
	var flags := (src as ArrayMesh).surface_get_format(0) if src is ArrayMesh else 0
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	if mesh.get_surface_count() == 0:
		return src
	mesh.surface_set_material(0, src.surface_get_material(0))
	return mesh


## Bolt-on silhouette detail: side skirts, ERA blocks, stowage, fuel drums,
## antennas and machine guns.  These do not change hitboxes or behaviour; they
## simply stop the low-poly hulls reading as smooth plastic figurines.
func _add_vehicle_detail() -> void:
	if variant == "":
		var armor := _mat(Color(0.79, 0.82, 0.72), 0.72, 0.12)
		var dark := _mat(Color(0.07, 0.08, 0.06), 0.70, 0.20)
		var metal := _mat(Color(0.41, 0.43, 0.42), 0.43, 0.56)
		metal.albedo_texture = STEEL_TEXTURE
		armor.albedo_texture = FieldVisuals.ARMOR_PAINT
		armor.uv1_scale = Vector3(3, 2, 1)
		match kind:
			Kind.TANK:
				# Track skirts and rubber flaps.
				for side in [-1.0, 1.0]:
					_box(self, Vector3(0.10, 0.52, 4.9),
							Vector3(side * 1.42, 0.62, 0.0), armor)
					_box(self, Vector3(0.16, 0.16, 4.7),
							Vector3(side * 1.40, 0.30, 0.0), dark)
				# ERA bricks across the glacis.
				for i in range(7):
					_box(self, Vector3(0.30, 0.16, 0.13),
							Vector3(-0.93 + i * 0.31, 0.98, -1.54), armor)
				# Rear fuel drums and stowage.
				for side in [-1.0, 1.0]:
					_cyl(self, 0.27, 0.82, Vector3(side * 0.92, 1.02, 2.55),
							metal, Vector3(0.0, 0.0, PI * 0.5))
				# Articulated turret mount + recoil barrel
				_turret = Node3D.new()
				_turret.name = "TurretMount"
				_turret.position = Vector3(0.0, 1.75, 1.92)
				add_child(_turret)
				for side in [-1.0, 1.0]:
					for i in range(3):
						_box(_turret, Vector3(0.22, 0.18, 0.30),
								Vector3(side * (0.62 + i * 0.13), 0.0,
										-0.55 + i * 0.26), armor,
								Vector3(0.0, side * 0.28, 0.0))
				_box(_turret, Vector3(1.10, 0.30, 0.55), Vector3(0.0, 0.38, 0.62), dark)
				_box(_turret, Vector3(0.12, 0.12, 0.62), Vector3(0.42, 0.62, -0.62), metal)
				_cyl(_turret, 0.014, 1.35, Vector3(-0.78, 0.75, 0.72), dark)
				_barrel = Node3D.new()
				_barrel.name = "BarrelPivot"
				_barrel.position = Vector3(0.0, 0.16, -1.76)
				_barrel_rest_z = _barrel.position.z
				_turret.add_child(_barrel)
				var axis := Vector3(PI * 0.5, 0.0, 0.0)
				_cyl(_barrel, 0.122, TANK_BARREL_LENGTH, Vector3.FORWARD * TANK_BARREL_LENGTH * 0.5, metal, axis)
				_cyl(_barrel, 0.17, 0.98, Vector3.FORWARD * 3.53, dark, axis)
				_cyl(_barrel, 0.14, 0.16, Vector3.FORWARD * (TANK_BARREL_LENGTH - 0.08), dark, axis)
			Kind.BMP, Kind.APC:
				for side in [-1.0, 1.0]:
					_box(self, Vector3(0.09, 0.46, 4.5),
							Vector3(side * 1.33, 0.55, 0.0), armor)
				_box(self, Vector3(0.90, 0.28, 0.42), Vector3(-0.55, 1.70, 1.65), dark)
				_box(self, Vector3(2.5, 0.16, 0.28), Vector3(0.0, 0.62, -2.95), dark)
				_turret = Node3D.new()
				_turret.name = "TurretMount"
				_turret.position = Vector3(0.10, 2.18, -0.65) if kind == Kind.BMP else Vector3(0.04, 2.61, -1.45)
				add_child(_turret)
				_cyl(_turret, 0.014, 1.25, Vector3(0.82, 0.60, 0.80), dark)
				_barrel = Node3D.new()
				_barrel.name = "BarrelPivot"
				_barrel.position = Vector3(0.0, 0.35, -0.45)
				_barrel_rest_z = _barrel.position.z
				_turret.add_child(_barrel)
				if kind == Kind.BMP:
					_cyl(_barrel, 0.065, 2.15, Vector3(0.0, 0.0, -0.575), metal,
							Vector3(PI * 0.5, 0.0, 0.0))
					_box(_turret, Vector3(0.30, 0.18, 0.40), Vector3(0.0, 0.39, -0.03), dark)
				else:
					_cyl(_barrel, 0.067, 3.52, Vector3(0.0, 0.0, -1.26), metal,
							Vector3(PI * 0.5, 0.0, 0.0))
					_box(_turret, Vector3(0.42, 0.26, 0.46), Vector3(0.55, 0.40, -0.20), metal)
					# BTR-90 sloped trim vane, rear waterjet shrouds, wheel hubs, and turret cage
					_box(self, Vector3(2.30, 0.14, 0.40), Vector3(0.0, 1.32, -2.55), armor,
							Vector3(-0.34, 0.0, 0.0))
					for side in [-1.0, 1.0]:
						_cyl(self, 0.18, 0.36, Vector3(side * 0.68, 0.92, 2.86), dark,
								Vector3(PI * 0.5, 0.0, 0.0))
						for wz in [-1.85, -0.62, 0.62, 1.85]:
							_cyl(self, 0.16, 0.12, Vector3(side * 1.46, 0.52, wz), dark,
									Vector3(0.0, 0.0, PI * 0.5))
					_box(_turret, Vector3(1.38, 0.20, 0.08), Vector3(0.0, 0.32, 0.86), metal)
			Kind.TRUCK:
				# Roof machine gun, spare wheel and antennas.
				_turret = Node3D.new()
				_turret.name = "TurretMount"
				_turret.position = Vector3(0.0, 2.78, -0.35)
				add_child(_turret)
				_box(_turret, Vector3(0.12, 0.12, 0.58), Vector3.ZERO, metal)
				_barrel = Node3D.new()
				_barrel.name = "BarrelPivot"
				_barrel.position = Vector3(0.0, 0.0, -0.28)
				_barrel_rest_z = _barrel.position.z
				_turret.add_child(_barrel)
				_cyl(_barrel, 0.030, 0.62, Vector3(0.0, 0.0, -0.32), metal,
						Vector3(PI * 0.5, 0.0, 0.0))
				_cyl(self, 0.38, 0.20, Vector3(0.0, 1.35, 2.42), dark,
						Vector3(PI * 0.5, 0.0, 0.0))
				_cyl(self, 0.014, 1.15, Vector3(-0.92, 2.35, 0.55), dark)
				_box(self, Vector3(2.15, 0.16, 0.20), Vector3(0.0, 0.95, -2.55), metal)
			Kind.SAM:
				# The radar turret is added separately; dress the hull with EW pods and mast braces.
				for side in [-1.0, 1.0]:
					_box(self, Vector3(0.10, 0.50, 4.7),
							Vector3(side * 1.35, 0.60, 0.0), armor)
					_box(self, Vector3(0.32, 0.42, 1.15),
							Vector3(side * 1.24, 1.56, 0.35), metal)
					_cyl(self, 0.025, 1.35, Vector3(side * 1.12, 2.45, 1.55), dark)
				_box(self, Vector3(1.2, 0.28, 0.5), Vector3(0.0, 1.75, 1.8), dark)
				_box(self, Vector3(1.45, 0.24, 0.85), Vector3(0.0, 1.98, -1.05), metal)
	if EnemyMarkingsScript.is_opfor_vehicle(self):
		var mark_box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.0, 1.8, 5.0)))
		if kind == Kind.HELI:
			mark_box = Vector3(3.6, 2.8, 12.0)
		elif kind == Kind.SHAHED:
			mark_box = Vector3(2.1, 0.9, 3.2)
		EnemyMarkingsScript.mark_vehicle(self, mark_box)


func _bind_variant_turret(model: Node3D) -> void:
	if _turret != null or _is_air() or variant in ["mlrs", "oreshnik", "ew_truck", "btr8"] \
			or (kind == Kind.SAM and variant == ""):
		return
	if model != null and is_instance_valid(model):
		for cname in ["Turret", "turret", "TurretMount", "GunTurret"]:
			var found := model.find_child(cname, true, false) as Node3D
			if found != null:
				_turret = found
				break
	if _turret != null:
		for bname in ["Barrel", "barrel", "BarrelPivot", "GunBarrel", "Cannon"]:
			var b := _turret.find_child(bname, true, false) as Node3D
			if b != null:
				_barrel = b
				_barrel_rest_z = b.position.z
				break
		return
	if kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM, Kind.TRUCK]:
		var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.0, 2.2, 6.0)))
		var metal := _mat(Color(0.16, 0.17, 0.19), 0.45, 0.65)
		var hull := _mat(Color(0.22, 0.25, 0.17), 0.78, 0.12)
		_turret = Node3D.new()
		_turret.name = "TurretMount"
		_turret.position = Vector3(0.0, box.y * 0.88, -box.z * 0.05)
		match variant:
			"mtsm": _turret.position.y = 3.17
			"spaag": _turret.position = Vector3(0.0, 2.25, -1.12)
		add_child(_turret)
		_box(_turret, Vector3(0.45, 0.24, 0.55), Vector3.ZERO, hull)
		_barrel = Node3D.new()
		_barrel.name = "BarrelPivot"
		_barrel.position = Vector3(0.0, 0.04, -0.26)
		_barrel_rest_z = _barrel.position.z
		_turret.add_child(_barrel)
		var blen := 1.45 if variant == "spaag" or kind == Kind.BMP else 0.95
		_cyl(_barrel, 0.045, blen, Vector3(0.0, 0.0, -blen * 0.5), metal, Vector3(PI * 0.5, 0.0, 0.0))


## Two exposed modules per vehicle.  The engine is at the rear (+Z, opposite
## the -Z nose) and the ammunition rack sits in the middle of the hull or in
## the turret.  Hits inside the module radius deal 60-70% extra damage; the
## first hit on each module also awards score, so a skilled pilot is rewarded
## for aiming instead of spraying the thickest armour.
func _setup_weak_spots() -> void:
	var box: Vector3 = _variant_get("box", MODEL_BOX.get(kind, Vector3(3.0, 1.7, 6.0)))
	var engine := Vector3(0.0, box.y * 0.55, box.z * 0.36)
	var ammo := Vector3(box.x * 0.30, box.y * 0.74, -box.z * 0.08)
	if kind == Kind.HELI:
		# Engine exhausts are under the rotor mast at the tail; the ammo bay is
		# in the forward fuselage behind the cockpit.
		engine = Vector3(0.0, 1.15, 4.9)
		ammo = Vector3(0.85, 1.05, -1.3)
	elif kind == Kind.SHAHED:
		engine = Vector3(0.0, 0.45, 1.45)
		ammo = Vector3(0.0, 0.55, 0.15)
	_register_weak_spot("engine", engine, 1.35, 1.70, 35)
	_register_weak_spot("ammo", ammo, 1.15, 1.60, 50)


func _register_weak_spot(spot_name: String, local_pos: Vector3, radius: float,
		damage_mult: float, bonus: int) -> void:
	_weak_spots.append({
		"name": spot_name,
		"pos": local_pos,
		"radius": radius,
		"mult": damage_mult,
		"bonus": bonus,
	})


func _weak_spot_multiplier(hit_position: Vector3) -> float:
	if hit_position == Vector3.ZERO or _weak_spots.is_empty():
		return 1.0
	var best := 1.0
	for spot in _weak_spots:
		var world: Vector3 = to_global(spot["pos"])
		var scaled_radius: float = float(spot["radius"]) * maxf(_base_scale.x / 1.20, 1.0)
		if hit_position.distance_to(world) > scaled_radius:
			continue
		best = maxf(best, float(spot["mult"]))
		var id: String = spot["name"]
		if not _weak_hits.has(id):
			_weak_hits[id] = true
			_bonus_points += int(spot["bonus"])
			ExplosionScript.spark_burst(get_parent(), world)
	return best


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _setup_shahed_propeller(model: Node3D) -> void:
	# The imported mesh is Z-up. The narrow shaft at local Y=0.906
	# separates both blades and their hub from the engine.
	const HUB := Vector3(0.0, 0.929, 0.192)
	var hull := model.find_child("model_model_0", true, false) as MeshInstance3D
	if not hull or not hull.mesh or hull.mesh.get_surface_count() != 1:
		return
	if _shahed_meshes.is_empty():
		var data := hull.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var fixed := PackedInt32Array()
		var rotating := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var rear := minf(vertices[a].y, minf(vertices[b].y, vertices[c].y)) > 0.906
			var part := rotating if rear else fixed
			part.append(a)
			part.append(b)
			part.append(c)
		if fixed.is_empty() or rotating.is_empty():
			return
		var material := hull.mesh.surface_get_material(0)
		data[Mesh.ARRAY_INDEX] = fixed
		var body := ArrayMesh.new()
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		body.surface_set_material(0, material)
		# Copy only the propeller vertices and keep the original UVs and shading.
		var blades := SurfaceTool.new()
		blades.begin(Mesh.PRIMITIVE_TRIANGLES)
		blades.set_material(material)
		var tangents: PackedFloat32Array = data[Mesh.ARRAY_TANGENT]
		for i in rotating:
			var t := i * 4
			blades.set_tangent(Plane(tangents[t], tangents[t + 1], tangents[t + 2], tangents[t + 3]))
			blades.set_normal(data[Mesh.ARRAY_NORMAL][i])
			blades.set_uv(data[Mesh.ARRAY_TEX_UV][i])
			blades.set_color(data[Mesh.ARRAY_COLOR][i])
			blades.add_vertex(vertices[i] - HUB)
		blades.index()
		_shahed_meshes.assign([body, blades.commit()])
	hull.mesh = _shahed_meshes[0]
	_pusher = MeshInstance3D.new()
	_pusher.name = "RearPropeller"
	_pusher.mesh = _shahed_meshes[1]
	_pusher.position = HUB
	hull.add_child(_pusher)


func _setup_glb_rotors(model: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	if meshes.is_empty():
		return
	var total := AABB()
	var first := true
	for mi in meshes:
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first:
			total = b
			first = false
		else:
			total = total.merge(b)
	var blades: Array[MeshInstance3D] = []
	var tail_blades: Array[MeshInstance3D] = []
	for mi in meshes:
		var b: AABB = mi.global_transform * mi.get_aabb()
		var s := b.size
		if s.y < total.size.y * 0.14 and s.x > total.size.x * 0.55 \
				and s.z > total.size.z * 0.55:
			blades.append(mi)
		elif s.x < total.size.x * 0.06 and s.y > s.x * 2.5 and s.z > s.x * 2.5 \
				and s.y < total.size.y * 0.55 \
				and (b.get_center().z - total.position.z) > total.size.z * 0.70:
			tail_blades.append(mi)
	_rotor = _make_rotor_pivot(model, blades, "MainRotor")
	_tail_rotor = _make_rotor_pivot(model, tail_blades, "TailRotor")


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if out.size() >= 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 0.0
		out.append(mi)
	for child in node.get_children():
		_collect_meshes(child, out)


func _make_rotor_pivot(parent: Node3D, parts: Array[MeshInstance3D],
		pivot_name: String) -> Node3D:
	if parts.is_empty():
		return null
	var union := AABB()
	var first := true
	for mi in parts:
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first:
			union = b
			first = false
		else:
			union = union.merge(b)
	var pivot := Node3D.new()
	pivot.name = pivot_name
	parent.add_child(pivot)
	pivot.global_position = union.get_center()
	for mi in parts:
		mi.reparent(pivot, true)
	return pivot


# ------------------------------------------------------------------ audio
func _setup_engine_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := _engine_stream_for_kind()
	if stream == null:
		return
	var airborne := kind == Kind.HELI or kind == Kind.SHAHED
	var heavy_armour := kind == Kind.TANK or kind == Kind.BMP or kind == Kind.SAM
	var unit_size := 44.0 if kind == Kind.HELI else (30.0 if kind == Kind.SHAHED else (24.0 if heavy_armour else 20.0))
	var max_distance := 720.0 if kind == Kind.HELI else (520.0 if kind == Kind.SHAHED else (360.0 if heavy_armour else 280.0))
	_engine_player = CombatSfxScript.make_looping_player(stream,
			float(ENGINE_DB.get(kind, 2.0)), unit_size, max_distance)
	# Route aerial vehicles and hostile armor engines through Combat so the
	# player's own drone buzz on Engine never masks an incoming helicopter.
	_engine_player.bus = &"Combat" if airborne else &"Engine"
	_engine_player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(_engine_player)
	_engine_player.play()
	# Tracked vehicles get a second clatter layer: the diesel alone reads as a
	# truck, the metallic clanks are what make tracked armor recognisable.
	if kind == Kind.TANK or kind == Kind.BMP or variant == "mtsm" or variant == "spaag":
		_track_player = CombatSfxScript.make_looping_player(
				CombatSfxScript.track_clatter_stream(), -10.0, 18.0, 220.0)
		_track_player.bus = &"Combat"
		_track_player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		add_child(_track_player)
		_track_player.play()
		_track_player.volume_db = -10.0
	# Wheeled platforms get a tire/gravel roll layer pitched by road speed.
	if (kind == Kind.APC or kind == Kind.SAM or kind == Kind.TRUCK) \
			and variant != "mtsm" and variant != "spaag":
		_wheel_player = CombatSfxScript.make_looping_player(
				CombatSfxScript.wheel_roll_stream(), -20.0, 16.0, 200.0)
		_wheel_player.bus = &"Combat"
		_wheel_player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		add_child(_wheel_player)
		_wheel_player.play()
	if OS.has_environment("DRONE_AUDIO_DEBUG"):
		print("[AUDIO] vehicle kind=", kind, " engine=", _engine_player != null,
				" track=", _track_player != null)
	if kind == Kind.HELI or kind == Kind.SHAHED:
		_base_engine_pitch = 1.0
	else:
		_base_engine_pitch = 0.86


func _engine_stream_for_kind() -> AudioStreamWAV:
	match variant:
		"cruise_missile":
			return CombatSfxScript.cruise_missile_stream()
		"recon_uav":
			return CombatSfxScript.recon_uav_stream()
		"spaag":
			return CombatSfxScript.bmp_engine_stream()
	match kind:
		Kind.TANK:
			return CombatSfxScript.tank_engine_stream()
		Kind.BMP:
			return CombatSfxScript.bmp_engine_stream()
		Kind.APC:
			return CombatSfxScript.apc_engine_stream()
		Kind.SAM:
			return CombatSfxScript.sam_engine_stream()
		Kind.HELI:
			return CombatSfxScript.heli_rotor_stream()
		Kind.SHAHED:
			return CombatSfxScript.shahed_engine_stream()
		_:
			return CombatSfxScript.truck_engine_stream()


func resume_audio() -> void:
	if is_destroyed or DisplayServer.get_name() == "headless":
		return
	if _engine_player != null and is_instance_valid(_engine_player) and not _engine_player.playing:
		_engine_player.play()
	if _track_player != null and is_instance_valid(_track_player) and not _track_player.playing:
		_track_player.play()
	if _wheel_player != null and is_instance_valid(_wheel_player) and not _wheel_player.playing:
		_wheel_player.play()


func _update_engine_audio(delta: float) -> void:
	if _engine_player == null or not is_instance_valid(_engine_player):
		return
	if is_destroyed:
		_engine_player.stop()
		if _track_player != null and is_instance_valid(_track_player):
			_track_player.stop()
		if _wheel_player != null and is_instance_valid(_wheel_player):
			_wheel_player.stop()
		return
	if not _engine_player.playing:
		_engine_player.play()
	var speed := _engine_speed
	var prev_speed := _audio_prev_speed
	var dv := speed - prev_speed
	_audio_prev_speed = speed
	var speed_ratio := clampf(speed / maxf(move_speed, 0.1), 0.0, 1.0)
	if kind == Kind.HELI:
		# Rotor discs turn at full flight RPM even while hovering in combat.
		speed_ratio = maxf(speed_ratio, 0.78 if _engaging else 0.65)

	# Rev surge: a hard throttle input lifts the whole engine note briefly.
	_accel_rev = maxf(_accel_rev - delta * 0.9, 0.0)
	if dv > 0.8:
		_accel_rev = minf(_accel_rev + clampf(dv * 0.06, 0.0, 0.35), 0.5)

	var target_pitch := _base_engine_pitch
	if kind == Kind.HELI:
		target_pitch = 0.96 + speed_ratio * 0.14
	elif kind == Kind.SHAHED:
		target_pitch = 0.98 + speed_ratio * 0.12
	else:
		target_pitch = _base_engine_pitch + speed_ratio * 0.42 + _accel_rev
	_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch,
			clampf(delta * 3.0, 0.0, 1.0))
	var base_db := float(ENGINE_DB.get(kind, 2.0))
	_engine_player.volume_db = clampf(base_db + speed_ratio * 3.0, -40.0, 0.0)

	if _track_player != null and is_instance_valid(_track_player):
		if not _track_player.playing:
			_track_player.play()
		_track_player.volume_db = lerpf(-22.0, -9.0, speed_ratio)
		_track_player.pitch_scale = 0.92 + speed_ratio * 0.26
	if _wheel_player != null and is_instance_valid(_wheel_player):
		if not _wheel_player.playing:
			_wheel_player.play()
		_wheel_player.volume_db = lerpf(-24.0, -5.0, speed_ratio)
		_wheel_player.pitch_scale = 0.90 + speed_ratio * 0.35

	# Pneumatic brake hiss on a sharp stop, if the player is close enough.
	_brake_cd = maxf(_brake_cd - delta, 0.0)
	if _brake_cd <= 0.0 and prev_speed > 3.5 and speed < 1.2:
		_brake_cd = 1.4
		var cam := get_viewport().get_camera_3d()
		if cam != null and global_position.distance_squared_to(cam.global_position) < 120.0 * 120.0:
			CombatSfxScript.play_air_brake(get_parent(), _muzzle_world(), -14.0)

	# Occasional exhaust pop under acceleration (trucks and tanks only).
	if kind == Kind.TRUCK or kind == Kind.TANK:
		_backfire_cd -= delta
		if _backfire_cd <= 0.0:
			_backfire_cd = randf_range(3.5, 9.0)
			if speed_ratio > 0.2:
				CombatSfxScript.play_backfire(get_parent(), _muzzle_world(), -19.0)


# ------------------------------------------------------------------ driving
func set_waypoints(points: Array) -> void:
	var lim := _arena_limit()
	_waypoints = PackedVector3Array()
	for p in points:
		var v: Vector3 = p
		v.x = clampf(v.x, -lim, lim)
		v.z = clampf(v.z, -lim, lim)
		_waypoints.append(v)
	_wp_index = 0
	_escort_goal_seek = false
	_retreating = false
	_watchdog_anchor = global_position
	_watchdog_stall = 0.0
	_watchdog_recoveries = 0
	_wp_best_dist = 1.0e9
	_wp_no_progress_time = 0.0
	_orbit_anchor = global_position
	_orbit_time = 0.0
	_orbit_max_r = 0.0
	_orbit_avoids = 0
	_replan_strikes = 0
	_detour_waypoints = PackedVector3Array()
	_avoid_hold = 0.0
	_water_detour_left = 0.0
	_stuck_time = 0.0
	_reverse_left = 0.0
	if kind == Kind.SHAHED:
		_shahed_phase = ShahedPhase.PATROL
		_shahed_phase_timer = 0.0
		_shahed_attack_cooldown = 0.0
		_shahed_attack_resolved = false
	var info := _sample_ground(global_position.x, global_position.z)
	_ground = info["y"]
	_ground_normal = info["normal"]
	if kind == Kind.HELI or kind == Kind.SHAHED:
		global_position.y = _ground + cruise_height
	else:
		global_position.y = _ground
	# Immediately orient nose (-Z) toward the next waypoint so the vehicle
	# starts already aligned with its route and never backs up on spawn.
	if _waypoints.size() > 1:
		var next_wp := _waypoints[1]
		var flat := next_wp - global_position
		flat.y = 0.0
		if flat.length_squared() > 0.01:
			rotation.y = atan2(-flat.x, -flat.z)
			_wp_index = 1


## Short-lived group snapshot so movement separation, corridor exclusions and
## ground probes do not re-query the scene tree every physics tick.
func _cached_group(group_name: String) -> Array:
	var tree := get_tree()
	if tree == null:
		return []
	if _group_cache.is_empty() or (_group_cache_timer <= 0.0 and _player_dist <= 320.0):
		_group_cache_timer = 0.25 if _player_dist < 160.0 else 0.8
		_group_cache.clear()
		for g in ["vehicle", "combat_target", "escort_convoy", "enemy_infantry"]:
			_group_cache[g] = tree.get_nodes_in_group(g)
	var cached: Array = _group_cache.get(group_name, [])
	return cached


func _sync_barrel_shape() -> void:
	var pose := global_transform.affine_inverse() * _barrel.global_transform
	_barrel_hit.transform = pose.translated_local(Vector3.FORWARD * (_barrel_hit.shape as BoxShape3D).size.z * 0.5)


func _physics_process(delta: float) -> void:
	if not is_destroyed and _barrel_hit and is_instance_valid(_barrel):
		_sync_barrel_shape()
	if _visuals and is_destroyed:
		_update_crash_fall(delta)
		return
	_update_mobile_lod(delta)
	# Keep the spin independent of AI throttling and waypoint changes.
	if _pusher and not is_destroyed and _visual_lod == 0:
		_pusher.rotation.y += delta * 38.0
	_group_cache_timer = maxf(0.0, _group_cache_timer - delta)
	_los_cache_timer = maxf(0.0, _los_cache_timer - delta)
	if _drone != null and is_instance_valid(_drone):
		_player_dist = global_position.distance_to(_drone.global_position)
	if _ai_low and _drone != null and is_instance_valid(_drone):
		var d2 := global_position.distance_squared_to(_drone.global_position)
		# Never spend skipped distant AI ticks on the first close-range
		# frame. That catch-up used to move the target up to four steps.
		if d2 <= 62500.0:
			_ai_accum = 0.0
		if d2 > 62500.0:
			var step := 4 if d2 > 202500.0 else 2
			_ai_tick += 1
			if _ai_tick % step != 0:
				_ai_accum = minf(_ai_accum + delta, 0.25)
				return
	delta = minf(delta + _ai_accum, 0.25)
	_ai_accum = 0.0
	var previous := global_position
	_combat_engage(delta)
	if kind == Kind.HELI:
		_apply_downwash(delta)
	if is_destroyed:
		_update_crash_fall(delta)
		_update_engine_audio(delta)
		return
	if _waypoints.is_empty():
		_engine_speed = 0.0
		_update_height(delta)
		_limit_close_motion(previous, delta)
		if _visuals:
			_update_field_motion(delta, previous)
			_update_engine_audio(delta)
			return
		_aim_turret(delta)
		if kind == Kind.HELI:
			if _rotor != null:
				_rotor.rotation.y += delta * 30.0
			if _tail_rotor != null:
				_tail_rotor.rotation.x += delta * 45.0
		if _radar != null:
			_radar.rotation.y += delta * _radar_spin
		_update_engine_audio(delta)
		return
	_update_halt(delta)
	var holding := _halt_left > 0.0
	var hovering := _engaging and kind == Kind.HELI
	var tank_hold := _engaging and kind == Kind.TANK
	if not holding and not hovering and not tank_hold and not _retreating:
		_move_along_route(delta)
	else:
		_step = _retreat_step if _retreating else 0.0
	_update_movement_watchdog(delta, holding, hovering, tank_hold)
	_enforce_map_bounds()
	_update_height(delta)
	_limit_close_motion(previous, delta)
	_engine_speed = _step / maxf(delta, 0.0001)
	if _visuals:
		_update_field_motion(delta, previous)
	else:
		_animate(delta)
		_aim_turret(delta)
	_update_engine_audio(delta)


func _limit_close_motion(previous: Vector3, delta: float) -> void:
	# A route recovery, altitude correction or building push-out must not
	# teleport the target away from the pilot on the last few metres.
	if _player_dist > 60.0:
		return
	var limit := maxf(8.0, move_speed * 1.5) * delta
	if previous.distance_squared_to(global_position) > limit * limit:
		global_position = previous.move_toward(global_position, limit)


func _update_field_motion(delta: float, previous: Vector3) -> void:
	var displacement := global_position - previous
	if _is_air():
		_flight_velocity = (displacement / maxf(delta, 0.001)).limit_length(90.0)
	_travel += displacement.dot(-global_basis.z.normalized())
	_step = 0.0
	var dt := _visuals.tick(delta)
	# Fire readiness reads the turret's actual angle. Only idle scans can pause.
	var aiming := _engaging or track_drone or is_instance_valid(ai_target) \
			or (hostile and _player_dist <= maxf(fire_range * 1.45, 110.0))
	if aiming:
		_aim_turret(delta)
	var model_shown := _vehicle_model != null and is_instance_valid(_vehicle_model) \
			and _vehicle_model.is_visible_in_tree() and _visual_lod == 0
	if dt <= 0.0 or not model_shown:
		if not _visuals._visible or not model_shown:
			_travel = 0.0
		if _dust and (not _visuals._visible or not model_shown):
			_dust.emitting = false
		return
	_step = _travel
	_travel = 0.0
	_scan_phase += dt
	if _vehicle_model and not _is_air():
		var speed := clampf(absf(_step) / dt / maxf(move_speed, 1.0), 0.0, 1.0)
		_vehicle_model.position.y = _rest_height + 0.003 * sin(_scan_phase * 37.0) \
				+ 0.019 * speed * sin(_susp_bump_phase * 1.3)
	_animate(dt)
	if not aiming:
		_aim_turret(dt)


func _move_along_route(delta: float) -> void:
	if kind == Kind.SHAHED:
		_move_shahed_along_route(delta)
		return
	if _waypoints.is_empty():
		_step = 0.0
		return
	var is_escort := is_in_group("escort_convoy") or not hostile
	if is_escort:
		var lvl_esc := _find_level_scene()
		if lvl_esc != null and lvl_esc.has_method("is_operator_launch_active") \
				and bool(lvl_esc.call("is_operator_launch_active")):
			return
	if is_escort and _escort_goal_seek and _waypoints.size() > 0:
		_wp_index = _waypoints.size() - 1
	if _replan_cd > 0.0:
		_replan_cd = maxf(0.0, _replan_cd - delta)
	var using_detour := not _detour_waypoints.is_empty() and not _is_air()
	var target := _detour_waypoints[0] if using_detour else _waypoints[_wp_index]
	var flat := target - global_position
	flat.y = 0.0
	var is_final_escort_wp := is_escort and not using_detour and _wp_index >= _waypoints.size() - 1
	var wp_reach := 8.0 if (kind == Kind.HELI or kind == Kind.SHAHED) else (
			(9.5 if _detour_waypoints.size() > 1 else 8.5) if using_detour else 8.0)
	var pass_by := not _is_air() and not is_final_escort_wp and flat.length() < 13.5 \
			and (using_detour or _avoid_hold > 0.0 or _water_detour_left > 0.0)
	if flat.length() < wp_reach or pass_by:
		if using_detour:
			_detour_waypoints.remove_at(0)
			if not _detour_waypoints.is_empty():
				target = _detour_waypoints[0]
				_wp_best_dist = 1.0e9
				_wp_no_progress_time = 0.0
			else:
				target = _waypoints[_wp_index]
				_wp_best_dist = 1.0e9
				_wp_no_progress_time = 0.0
		elif is_escort:
			if _wp_index < _waypoints.size() - 1:
				_wp_index += 1
				_wp_best_dist = 1.0e9
				_wp_no_progress_time = 0.0
				_replan_strikes = 0
			else:
				_step = 0.0
				return
			target = _waypoints[_wp_index]
		else:
			_wp_index = (_wp_index + 1) % _waypoints.size()
			_wp_best_dist = 1.0e9
			_wp_no_progress_time = 0.0
			_replan_strikes = 0
			target = _waypoints[_wp_index]
		flat = target - global_position
		flat.y = 0.0
		if flat.length_squared() < 0.01:
			_step = 0.0
			return

	var desired_yaw := atan2(-flat.x, -flat.z)
	var effective_speed_boost := 1.0
	if meander_amplitude > 0.0 and not _engaging and not using_detour \
			and _avoid_hold <= 0.0 and flat.length() > 24.0 \
			and kind != Kind.HELI and kind != Kind.SHAHED:
		var m_scale := 0.35 if _frontline_map() in ["ruins", "lis_forest_freestyle"] else 1.0
		_weave_phase += delta * (0.75 if kind == Kind.TANK else 1.25)
		desired_yaw += sin(_weave_phase) * meander_amplitude * m_scale
	var sep_speed_mult := 1.0
	if kind != Kind.HELI and kind != Kind.SHAHED:
		var cur_fwd := -global_transform.basis.z
		cur_fwd.y = 0.0
		if cur_fwd.length_squared() > 0.001:
			cur_fwd = cur_fwd.normalized()
			var right := Vector3(cur_fwd.z, 0.0, -cur_fwd.x)
			for node in _cached_group("vehicle"):
				if node == self or node == null or not is_instance_valid(node) or not (node is Node3D):
					continue
				if node.get("is_destroyed") == true:
					continue
				var other_kind: int = (int(node.get("kind")) if node.get("kind") != null else 0)
				if other_kind == Kind.HELI or other_kind == Kind.SHAHED:
					continue
				var to_other: Vector3 = (node as Node3D).global_position - global_position
				to_other.y = 0.0
				var d := to_other.length()
				var other_half: float = (float(node.get("_half_len")) if node.get("_half_len") != null else 0.0)
				var safe_d: float = _half_len + other_half + 1.8
				if d > 0.05 and d < safe_d:
					var dir_other := to_other / d
					var ahead := cur_fwd.dot(dir_other)
					if ahead > 0.25:
						var lat_sign := -1.0 if right.dot(dir_other) >= 0.0 else 1.0
						if absf(right.dot(dir_other)) < 0.22:
							# Head-on approach: deterministic right-hand passing prevents deadlock.
							lat_sign = 1.0
						desired_yaw += lat_sign * clampf((1.0 - d / safe_d) * 0.95, 0.20, 0.85)
						if d < safe_d * 0.72 and ahead > 0.62 and get_instance_id() < node.get_instance_id():
							sep_speed_mult = minf(sep_speed_mult, 0.35)
	if _is_air():
		var lim := _arena_limit()
		var margin := 14.0
		if absf(global_position.x) > lim - margin or absf(global_position.z) > lim - margin:
			var fwd_desired := Vector3(-sin(desired_yaw), 0.0, -cos(desired_yaw))
			var moving_out := (global_position.x > lim - margin and fwd_desired.x > 0.0) \
					or (global_position.x < -(lim - margin) and fwd_desired.x < 0.0) \
					or (global_position.z > lim - margin and fwd_desired.z > 0.0) \
					or (global_position.z < -(lim - margin) and fwd_desired.z < 0.0)
			if moving_out:
				var inward := Vector3(-global_position.x, 0.0, -global_position.z)
				if inward.length_squared() > 0.01:
					desired_yaw = lerp_angle(desired_yaw, atan2(-inward.x, -inward.z), 0.72)

	if _frontline_map() == "airport" and not _is_air():
		_update_predictive_corridor(delta, desired_yaw, move_speed,
				flat.normalized(), is_escort)
		if _corridor_direct_clear < 0.85:
			desired_yaw = lerp_angle(desired_yaw, _corridor_yaw, 0.45)
	else:
		_corridor_speed = 1.0
	if _water_detour_left > 0.0:
		_water_detour_left = maxf(0.0, _water_detour_left - delta)
		desired_yaw = lerp_angle(desired_yaw, _water_detour_yaw,
				clampf(_water_detour_left / 0.65, 0.25, 1.0))
	if _avoid_hold > 0.0:
		_avoid_hold = maxf(0.0, _avoid_hold - delta)
		var wp_dir := flat.normalized()
		var wp_clear := not _is_path_blocked(wp_dir, _half_len + 6.0) \
				and not _is_water_hazard(global_position.x + wp_dir.x * 6.0, global_position.z + wp_dir.z * 6.0)
		if wp_clear and _avoid_hold < 0.65:
			_avoid_hold = 0.0
		else:
			desired_yaw = lerp_angle(desired_yaw, _avoid_smooth_yaw,
					clampf(_avoid_hold / 0.55, 0.35, 1.0))
	var prev_yaw := rotation.y
	var yaw_diff := angle_difference(rotation.y, desired_yaw)
	if _reverse_left <= 0.0:
		var eff_turn := _turn_rate * (1.45 if (not _is_air() and absf(yaw_diff) > deg_to_rad(85.0)) else 1.0)
		rotation.y = lerp_angle(rotation.y, desired_yaw, 1.0 - exp(-maxf(delta, 0.001) * eff_turn))
	_yaw_vel = angle_difference(prev_yaw, rotation.y) / maxf(delta, 0.001)
	_steer_angle = clampf(yaw_diff * 0.65, -0.46, 0.46)

	# Distinct speed modulation by unit type:
	var effective_speed := move_speed * _damage_speed_mult * effective_speed_boost \
			* sep_speed_mult * _corridor_speed
	if kind == Kind.TRUCK and hostile and _drone != null and is_instance_valid(_drone):
		# Reconnaissance/supply Tigr accelerates when an armed drone approaches!
		var d_dist := global_position.distance_to(_drone.global_position)
		if d_dist < 85.0:
			effective_speed = move_speed * 1.45 * _damage_speed_mult * sep_speed_mult
	elif kind != Kind.HELI and kind != Kind.SHAHED:
		# Slow down sharply on tight turns (>95 deg) while boosting turn rate so
		# tracked/wheeled vehicles pivot cleanly out of narrow pockets without stalling.
		var abs_yaw := absf(yaw_diff)
		var turn_factor := 0.18 if abs_yaw > deg_to_rad(95.0) \
				else clampf(1.0 - (abs_yaw / PI) * 0.78, 0.24, 1.0)
		effective_speed *= turn_factor

	# Aerial units bank smoothly into turns; ground units align to terrain slope in _update_height.
	if kind == Kind.HELI:
		rotation.z = lerpf(rotation.z, clampf(-yaw_diff * 0.35, -0.32, 0.32), clampf(delta * 3.0, 0.0, 1.0))
		rotation.x = lerpf(rotation.x, deg_to_rad(-6.0), clampf(delta * 2.5, 0.0, 1.0))
	elif kind == Kind.SHAHED:
		rotation.z = lerpf(rotation.z, clampf(-yaw_diff * 0.45, -0.40, 0.40), clampf(delta * 3.0, 0.0, 1.0))
		rotation.x = 0.0

	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	else:
		forward = Vector3.FORWARD
	_step = effective_speed * delta

	if _reverse_left > 0.0:
		_reverse_left = maxf(0.0, _reverse_left - delta)

	var blocked := false
	if kind != Kind.HELI and kind != Kind.SHAHED and _reverse_left <= 0.0:
		var look_ahead := _step + (3.4 if is_escort else 2.2)
		blocked = _is_path_blocked(forward, look_ahead)
		if blocked:
			# Try whisker steering angles with side-consistency bias so obstacles/shorelines never oscillate.
			var steered := false
			var probe_angles := [26.0, 48.0, 72.0, 98.0, 126.0, -26.0, -48.0, -72.0, -98.0, -126.0] if _avoid_side >= 0.0 \
					else [-26.0, -48.0, -72.0, -98.0, -126.0, 26.0, 48.0, 72.0, 98.0, 126.0]
			for ang_deg: float in probe_angles:
				var test_dir := forward.rotated(Vector3.UP, deg_to_rad(ang_deg)).normalized()
				if not _is_path_blocked(test_dir, look_ahead * 0.95) \
						and not _is_water_hazard(global_position.x + test_dir.x * 4.5, global_position.z + test_dir.z * 4.5) \
						and not _is_water_hazard(global_position.x + test_dir.x * 9.0, global_position.z + test_dir.z * 9.0):
					var steer_yaw := atan2(-test_dir.x, -test_dir.z)
					_avoid_side = 1.0 if ang_deg >= 0.0 else -1.0
					_avoid_smooth_yaw = steer_yaw
					_avoid_hold = maxf(_avoid_hold, 1.55)
					_orbit_avoids += 1
					rotation.y = lerp_angle(rotation.y, steer_yaw, 1.0 - exp(-maxf(delta, 0.001) * (_turn_rate * 2.6 + 2.4)))
					var hull_fwd := -global_transform.basis.z
					hull_fwd.y = 0.0
					if hull_fwd.length_squared() > 0.0001:
						forward = hull_fwd.normalized()
					else:
						forward = test_dir
					var align_mul := clampf(cos(angle_difference(rotation.y, steer_yaw)), 0.30, 1.0)
					_step = effective_speed * 0.76 * align_mul * delta
					blocked = false
					steered = true
					_stuck_time = maxf(0.0, _stuck_time - delta * 0.4)
					break
			if not steered:
				_orbit_avoids += 1
				_step = 0.0
				_stuck_time += delta
				if _stuck_time > 0.85:
					_stuck_time = 0.0
					if not _replan_around_obstacle(is_escort):
						if not is_escort:
							_wp_index = (_wp_index + 1) % max(_waypoints.size(), 1)
							_wp_best_dist = 1.0e9
							_wp_no_progress_time = 0.0
					if _last_obstacle_normal != Vector3.ZERO:
						var avoid_dir := forward.bounce(_last_obstacle_normal).normalized()
						avoid_dir.y = 0.0
						if avoid_dir.length_squared() > 0.01:
							rotation.y = lerp_angle(rotation.y, atan2(-avoid_dir.x, -avoid_dir.z), 0.55)
					_avoid_side = -_avoid_side if _avoid_side != 0.0 else 1.0
					_reverse_left = 1.05
		else:
			_stuck_time = maxf(0.0, _stuck_time - delta * 0.5)

	var lim := _arena_limit()
	if _reverse_left > 0.0 and kind != Kind.HELI and kind != Kind.SHAHED:
		# Rotate while backing out so the nose swings clear of the dead-end pocket.
		var rev_turn := (1.0 if _avoid_side >= 0.0 else -1.0) * _turn_rate * 0.9 * delta
		rotation.y += rev_turn
		var rev_pos := global_position - forward * effective_speed * 0.62 * delta
		if absf(rev_pos.x) <= lim and absf(rev_pos.z) <= lim \
				and not _is_water_hazard(rev_pos.x, rev_pos.z) \
				and not _is_path_blocked(-forward, 1.8):
			global_position = rev_pos
		else:
			_reverse_left = 0.0
	elif not blocked:
		var next_pos := global_position + forward * _step
		if _is_air():
			global_position = _air_route_step(forward, _step)
		elif not _is_water_hazard(next_pos.x, next_pos.z):
			# Same tangential slide for ground units so a new structure zone
			# never becomes a dead end.
			global_position = _air_route_step(forward, _step, true)
		else:
			# Water ahead: steering toward a dry heading is far better than the
			# old hard stop + waypoint wrap, which made the village escort sit
			# in a shallow pond forever (and could wrap an escort back to wp 0).
			var rescued := false
			var best_dir := Vector3.ZERO
			var best_diff := 1.0e9
			var best_side := 0.0
			for ang_deg: float in [28.0, -28.0, 58.0, -58.0, 90.0, -90.0, 130.0, -130.0]:
				var test_dir := forward.rotated(Vector3.UP, deg_to_rad(ang_deg)).normalized()
				var probe_near := global_position + test_dir * maxf(_step + 5.0, 5.5)
				var probe_far := global_position + test_dir * 10.5
				if _is_water_hazard(probe_near.x, probe_near.z) or _is_water_hazard(probe_far.x, probe_far.z):
					continue
				var test_yaw := atan2(-test_dir.x, -test_dir.z)
				var diff := absf(angle_difference(desired_yaw, test_yaw))
				# Prefer the side we already committed to so shoreline tangents do not flip-flop.
				if _avoid_side != 0.0 and signf(ang_deg) != _avoid_side:
					diff += 0.35
				if diff < best_diff:
					best_diff = diff
					best_dir = test_dir
					best_side = 1.0 if ang_deg >= 0.0 else -1.0
			if best_dir != Vector3.ZERO:
				if _water_detour_left <= 0.0:
					_water_detour_yaw = atan2(-best_dir.x, -best_dir.z)
					_water_detour_left = 2.2
					_avoid_side = best_side
					_orbit_avoids += 1
				rotation.y = lerp_angle(rotation.y, _water_detour_yaw,
						1.0 - exp(-maxf(delta, 0.001) * (_turn_rate * 2.4 + 1.8)))
				var cur_hull := -global_transform.basis.z
				cur_hull.y = 0.0
				forward = cur_hull.normalized() if cur_hull.length_squared() > 0.0001 else best_dir
				var water_align := clampf(cos(angle_difference(rotation.y, _water_detour_yaw)), 0.25, 1.0)
				_step = effective_speed * 0.65 * water_align * delta
				rescued = true
			if not rescued:
				var level := _find_level_scene()
				if level != null and level.has_method("_find_dry_spot"):
					var dry: Vector2 = level.call("_find_dry_spot",
							global_position.x, global_position.z)
					var to_dry := Vector3(dry.x - global_position.x, 0.0,
							dry.y - global_position.z)
					if to_dry.length_squared() > 0.01:
						forward = to_dry.normalized()
						_water_detour_yaw = atan2(-forward.x, -forward.z)
						_water_detour_left = 2.2
						rotation.y = lerp_angle(rotation.y, _water_detour_yaw,
								1.0 - exp(-maxf(delta, 0.001) * (_turn_rate * 2.6 + 2.0)))
						_step = effective_speed * 0.5 * delta
						rescued = true
			if not rescued:
				_step = 0.0
				rotation.y += clampf(delta * 2.5, 0.05, 0.35)
			else:
				# Choosing a dry heading/step only helps if we actually apply it.
				global_position = _air_route_step(forward, _step, true)
	_enforce_map_bounds()


## Displacement watchdog shared by every ground vehicle.  It runs after route
## movement and only counts windows where the unit should be driving; random
## halts, tank firing holds, aerial hover and legitimate mobility kills are
## excluded.  A stale retreat flag, a blocked nav segment or a bad waypoint on
## another map is recovered without touching mission code.
func _update_movement_watchdog(delta: float, holding: bool, hovering: bool,
		tank_hold: bool) -> void:
	if is_destroyed or _is_air() or _damage_speed_mult <= 0.01 \
			or holding or hovering or tank_hold or _waypoints.size() <= 1:
		_watchdog_anchor = global_position
		_watchdog_stall = 0.0
		_orbit_anchor = global_position
		_orbit_time = 0.0
		_orbit_max_r = 0.0
		_orbit_avoids = 0
		return
	if is_in_group("escort_convoy") and not _waypoints.is_empty() \
			and _wp_index >= _waypoints.size() - 1 \
			and global_position.distance_to(_waypoints[_wp_index]) < 8.0:
		# The convoy is parked at its final checkpoint: arrival is success.
		_watchdog_anchor = global_position
		_watchdog_stall = 0.0
		_orbit_anchor = global_position
		_orbit_time = 0.0
		_orbit_max_r = 0.0
		_orbit_avoids = 0
		return
	if _watchdog_anchor == Vector3.ZERO:
		_watchdog_anchor = global_position
	if _orbit_anchor == Vector3.ZERO:
		_orbit_anchor = global_position
	var is_escort := is_in_group("escort_convoy") or not hostile
	# Macro cul-de-sac / donut detector: if the vehicle has repeatedly avoided
	# obstacles while trapped inside a small (<12m) pocket for 6.0s, pick the
	# longest open exit corridor and pivot straight out of the pocket.
	_orbit_time += delta
	_orbit_max_r = maxf(_orbit_max_r, Vector2(global_position.x - _orbit_anchor.x, global_position.z - _orbit_anchor.z).length())
	if _orbit_time >= 4.5:
		var was_trapped := _orbit_max_r < 12.0 and _orbit_avoids >= 2
		_orbit_anchor = global_position
		_orbit_time = 0.0
		_orbit_max_r = 0.0
		_orbit_avoids = 0
		if was_trapped:
			_escape_pocket(is_escort)
			return
	# Orbit / donut detection: driving continuously without getting closer to
	# the active waypoint means a wide building or blocked waypoint is trapping
	# the vehicle in a steering loop.
	var has_detour := not _detour_waypoints.is_empty()
	var goal_wp := _detour_waypoints[0] if has_detour \
			else _waypoints[clampi(_wp_index, 0, _waypoints.size() - 1)]
	var dist_to_wp := Vector2(goal_wp.x - global_position.x, goal_wp.z - global_position.z).length()
	if dist_to_wp < _wp_best_dist - 1.5:
		_wp_best_dist = dist_to_wp
		_wp_no_progress_time = 0.0
	else:
		_wp_no_progress_time += delta
		var progress_limit := 4.5 if has_detour else (6.5 if is_escort else 5.2)
		if _wp_no_progress_time >= progress_limit:
			_wp_no_progress_time = 0.0
			_wp_best_dist = 1.0e9
			_avoid_hold = 0.0
			if has_detour:
				_detour_waypoints.remove_at(0)
				if _detour_waypoints.is_empty() and not is_escort and _waypoints.size() > 1:
					_wp_index = (_wp_index + 1) % _waypoints.size()
					_replan_strikes = 0
			elif not is_escort and _replan_strikes >= 1 and _waypoints.size() > 1:
				# Already tried replanning toward this patrol waypoint; move on instead of looping.
				_wp_index = (_wp_index + 1) % _waypoints.size()
				_detour_waypoints = PackedVector3Array()
				_replan_strikes = 0
			else:
				_replan_strikes += 1
				if not _replan_around_obstacle(is_escort):
					if is_escort and _wp_index < _waypoints.size() - 1:
						_wp_index += 1
					elif not is_escort and _waypoints.size() > 1:
						_wp_index = (_wp_index + 1) % _waypoints.size()
						_replan_strikes = 0
			return
	if global_position.distance_to(_watchdog_anchor) > 0.6:
		_watchdog_anchor = global_position
		_watchdog_stall = 0.0
		return
	_watchdog_stall += delta
	if _watchdog_stall < 3.0:
		return
	_watchdog_stall = 0.0
	_watchdog_anchor = global_position
	_watchdog_recoveries += 1
	_recover_from_stall()


func _replan_around_obstacle(is_escort: bool) -> bool:
	if _replan_cd > 0.0 or _is_air() or _waypoints.is_empty():
		return false
	var level := _find_level_scene()
	if level == null or not level.has_method("_find_ground_y"):
		return false
	_replan_cd = 4.5
	var goal_idx := (_waypoints.size() - 1) if is_escort else clampi(_wp_index, 0, _waypoints.size() - 1)
	var goal := _waypoints[goal_idx]
	if not is_escort and not GroundRoutePlannerScript.is_point_clear(level, goal, 4.6):
		# Current patrol waypoint itself is obstructed: skip to the next leg.
		_wp_index = (_wp_index + 1) % _waypoints.size()
		goal = _waypoints[_wp_index]
	var planned := GroundRoutePlannerScript.plan(level, global_position, goal, 5.2, _arena_limit())
	if planned.size() < 2:
		# Tight forest trails or alleys: retry with vehicle-width clearance.
		planned = GroundRoutePlannerScript.plan(level, global_position, goal, 4.0, _arena_limit())
	if planned.size() >= 2:
		if is_escort:
			var end_p: Vector3 = planned[planned.size() - 1]
			if Vector2(end_p.x - goal.x, end_p.z - goal.z).length() > 35.0:
				return false
			var det_e := PackedVector3Array()
			for i in range(1, planned.size()):
				det_e.append(planned[i])
			_detour_waypoints = det_e
		else:
			if planned.size() == 2 and Vector2(planned[1].x - goal.x, planned[1].z - goal.z).length() < 8.0:
				# Straight-line replan to the same blocked patrol goal adds no detour; skip waypoint instead.
				return false
			var det := PackedVector3Array()
			for i in range(1, planned.size()):
				det.append(planned[i])
			_detour_waypoints = det
		_wp_best_dist = 1.0e9
		_wp_no_progress_time = 0.0
		_avoid_hold = 0.0
		return true
	return false


func _escape_pocket(is_escort: bool) -> void:
	if _is_air() or _waypoints.is_empty():
		return
	_avoid_hold = 0.0
	_water_detour_left = 0.0
	_stuck_time = 0.0
	_reverse_left = 0.0
	_wp_best_dist = 1.0e9
	_wp_no_progress_time = 0.0
	_avoid_side = -_avoid_side if _avoid_side != 0.0 else 1.0
	if not is_escort and _waypoints.size() > 1:
		_wp_index = (_wp_index + 1) % _waypoints.size()
		_replan_strikes = 0
	var goal_idx := (_waypoints.size() - 1) if is_escort else clampi(_wp_index, 0, _waypoints.size() - 1)
	var goal := _waypoints[goal_idx]
	var to_goal := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	var goal_dir := to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3.FORWARD
	var lim := _arena_limit() - 8.0
	var level := _find_level_scene()
	var best_dir := Vector3.ZERO
	var best_reach := 0.0
	var best_score := -1.0e9
	for i in range(16):
		var ang := TAU * float(i) / 16.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var reach := 0.0
		for probe: float in [6.0, 12.0, 18.0, 24.0]:
			var tp := global_position + dir * probe
			if absf(tp.x) > lim or absf(tp.z) > lim or _is_water_hazard(tp.x, tp.z):
				break
			if _is_path_blocked(dir, probe):
				break
			if level != null and not GroundRoutePlannerScript.is_point_clear(level, tp, 4.4):
				break
			reach = probe
		if reach > 0.0:
			var sc := reach * 2.0 + dir.dot(goal_dir) * 4.0
			if sc > best_score:
				best_score = sc
				best_dir = dir
				best_reach = reach
	if best_dir != Vector3.ZERO:
		var exit_dist := clampf(best_reach, 6.0, 20.0)
		var exit_pt := global_position + best_dir * exit_dist
		exit_pt.x = clampf(exit_pt.x, -lim, lim)
		exit_pt.z = clampf(exit_pt.z, -lim, lim)
		var info := _sample_ground(exit_pt.x, exit_pt.z)
		exit_pt.y = float(info["y"])
		var det := PackedVector3Array([exit_pt])
		if level != null and level.has_method("_find_ground_y"):
			var tail := GroundRoutePlannerScript.plan(level, exit_pt, goal, 5.2, _arena_limit())
			if tail.size() < 2:
				tail = GroundRoutePlannerScript.plan(level, exit_pt, goal, 4.0, _arena_limit())
			for j in range(1, tail.size()):
				det.append(tail[j])
		_detour_waypoints = det
		_replan_cd = 4.5
		return
	_replan_cd = 0.0
	_replan_around_obstacle(is_escort)


func _recover_from_stall() -> void:
	_retreating = false
	_reverse_left = 0.0
	_stuck_time = 0.0
	_avoid_hold = 0.0
	var is_escort := is_in_group("escort_convoy")
	if is_escort:
		if not _replan_around_obstacle(true):
			_escort_goal_seek = true
			if _waypoints.size() > 1:
				_wp_index = _waypoints.size() - 1
	elif _waypoints.size() > 1:
		_wp_index = (_wp_index + 1) % _waypoints.size()
		_wp_best_dist = 1.0e9
		_wp_no_progress_time = 0.0
		_replan_around_obstacle(false)
	if _watchdog_recoveries >= 3:
		# Three stalled windows in a row: the segment itself is unusable.
		_watchdog_recoveries = 0
		_nudge_toward_route()


## Last-resort placement onto the next clear spot of the current leg.  Keeps
## the unit inside the arena and out of water; only fires after ~9 s of real
## immobility, so normal encounters never see it.
func _nudge_toward_route() -> void:
	if _waypoints.is_empty():
		return
	var target := _detour_waypoints[0] if not _detour_waypoints.is_empty() \
			else _waypoints[clampi(_wp_index, 0, _waypoints.size() - 1)]
	var flat := target - global_position
	flat.y = 0.0
	if flat.length_squared() < 4.0 and _waypoints.size() > 1:
		target = _waypoints[(_wp_index + 1) % _waypoints.size()]
		flat = target - global_position
		flat.y = 0.0
	if flat.length_squared() < 0.01:
		return
	var dir := flat.normalized()
	var lim := _arena_limit() - 2.0
	# Try straight toward route first, then angled open exits so a dead-end wall
	# never blocks the short crawl nudge.
	for ang_deg: float in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		var cand_dir := dir.rotated(Vector3.UP, deg_to_rad(ang_deg))
		for dist in [1.85, 1.1]:
			var cand := global_position + cand_dir * float(dist)
			cand.x = clampf(cand.x, -lim, lim)
			cand.z = clampf(cand.z, -lim, lim)
			if _is_water_hazard(cand.x, cand.z):
				continue
			if not _is_air() and _is_path_blocked(cand_dir, float(dist) + 1.0):
				continue
			var info := _sample_ground(cand.x, cand.z)
			global_position = _avoid_structures(
					Vector3(cand.x, float(info["y"]), cand.z))
			rotation.y = atan2(-cand_dir.x, -cand_dir.z)
			return


## Escort mission recovery: clear stuck state and dynamically re-plan a clean
## obstacle-free route from the convoy's current position to the final checkpoint.
func escort_emergency_advance() -> void:
	_stuck_time = 0.0
	_reverse_left = 0.0
	_retreating = false
	_avoid_hold = 0.0
	_watchdog_anchor = global_position
	_watchdog_stall = 0.0
	_orbit_anchor = global_position
	_orbit_time = 0.0
	_orbit_max_r = 0.0
	_wp_no_progress_time = 0.0
	_wp_best_dist = 1.0e9
	_replan_cd = 0.0
	_escort_goal_seek = true
	if _waypoints.size() > 1 and _wp_index < _waypoints.size() - 1:
		_wp_index = _waypoints.size() - 1
	_replan_around_obstacle(true)


## Shahed-136 route patrol.  The drone is a target for the player, not an
## attacker: it flies its authored loop at cruise altitude and never dives at,
## rams, or damages the player.  Keeping it on rails also makes the interception
## mission deterministic and removes the old circling/overshoot behaviour.
## Recon UAV: loiters on a circle at cruise_height above ground.  The orbit
## angle is re-derived from the real position each tick, so detours around
## structures self-correct instead of desynchronising.
func _move_recon_orbit(delta: float) -> void:
	var lim := _arena_limit()
	if not _recon_ready:
		_recon_ready = true
		_recon_dir = 1.0 if randf() < 0.5 else -1.0
		var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
		_recon_center = global_position + right * RECON_ORBIT_RADIUS * _recon_dir
		var c_lim := maxf(lim - RECON_ORBIT_RADIUS - 20.0, 0.0)
		_recon_center.x = clampf(_recon_center.x, -c_lim, c_lim)
		_recon_center.z = clampf(_recon_center.z, -c_lim, c_lim)
		_recon_center.y = 0.0
	var rel := Vector2(global_position.x - _recon_center.x, global_position.z - _recon_center.z)
	var ang := atan2(rel.y, rel.x)
	var speed := move_speed * _damage_speed_mult
	var lead := ang + _recon_dir * clampf(speed * 0.8 / RECON_ORBIT_RADIUS, 0.05, 0.6)
	var aim := Vector3(_recon_center.x + cos(lead) * RECON_ORBIT_RADIUS, 0.0,
			_recon_center.z + sin(lead) * RECON_ORBIT_RADIUS)
	var to_aim := aim - global_position
	to_aim.y = 0.0
	if to_aim.length_squared() < 0.01:
		_step = 0.0
		return
	var desired_yaw := atan2(-to_aim.x, -to_aim.z)
	var yaw_diff := angle_difference(rotation.y, desired_yaw)
	var prev_yaw := rotation.y
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * _turn_rate, 0.0, 1.0))
	_yaw_vel = angle_difference(prev_yaw, rotation.y) / maxf(delta, 0.001)
	rotation.z = lerpf(rotation.z, clampf(-_recon_dir * 0.22 - yaw_diff * 0.1, -0.32, 0.32),
			clampf(delta * 2.0, 0.0, 1.0))
	rotation.x = lerpf(rotation.x, 0.0, clampf(delta * 2.8, 0.0, 1.0))
	_step = speed * delta
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	global_position = _air_route_step(forward.normalized(), _step)
	_enforce_map_bounds()


## Fire a staggered, dodgeable salvo. Recheck the current player and cover
## for every launch, including a craft switch or respawn between rockets.
func _update_mlrs_salvo(delta: float) -> void:
	var level := _find_level_scene()
	var player := level.get_node_or_null("Drone") as Drone if level != null else null
	_drone = player
	if not is_instance_valid(player) or not player.visible or player.is_queued_for_deletion() \
			or player.flight_controller == null or not player.flight_controller.state_armed \
			or level.get("_mission_finished") == true or level.get("_victory_scheduled") == true:
		_mlrs_remaining = 0
		return
	_mlrs_cd -= delta
	if _mlrs_cd > 0.0:
		return
	var origin := _muzzle_world()
	var offset := _drone.global_position - origin
	var distance := offset.length()
	if distance > fire_range or distance < 3.0:
		_mlrs_remaining = 0
		return
	var query := PhysicsRayQueryParameters3D.create(origin, _drone.global_position, 1, [get_rid()])
	var obstacle := get_world_3d().direct_space_state.intersect_ray(query)
	if not obstacle.is_empty() and obstacle.collider != _drone:
		_mlrs_cd = 0.18
		return
	if _mlrs_remaining == 0:
		_mlrs_remaining = MLRS_ROCKETS
	var index := MLRS_ROCKETS - _mlrs_remaining
	var lead := player.linear_velocity * (distance / tracer_speed)
	var direction := (offset + lead.limit_length(distance * 0.5)).normalized()
	var spread := 0.012 / maxf(Global.get_difficulty_enemy_accuracy_scale(), 0.25)
	if index > 0:
		direction = (direction + Vector3(randf_range(-spread, spread),
				randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	var parent := get_parent()
	TracerScript.fire_enemy(parent, origin, direction, tracer_speed, tracer_damage, self,
			AATracer.Round.ROCKET, player, ["aa_tracer", "mlrs_rocket"])
	_weapon_report(origin, direction)
	_mlrs_remaining -= 1
	_mlrs_cd = 0.22 if _mlrs_remaining > 0 else MLRS_SALVO_INTERVAL


func _move_shahed_along_route(delta: float) -> void:
	if _waypoints.is_empty():
		_step = 0.0
		return
	if variant == "recon_uav":
		_move_recon_orbit(delta)
		return
	if _wp_index < 0 or _wp_index >= _waypoints.size():
		_wp_index = 0
	_shahed_phase = ShahedPhase.PATROL

	var route_target := _waypoints[_wp_index]
	var route_flat := route_target - global_position
	route_flat.y = 0.0
	if route_flat.length() < 8.0:
		_wp_index = (_wp_index + 1) % _waypoints.size()
		route_target = _waypoints[_wp_index]
		route_flat = route_target - global_position
		route_flat.y = 0.0

	var desired_yaw := atan2(-route_flat.x, -route_flat.z)
	var speed_boost := 1.0

	var lim := _arena_limit()
	var margin := 12.0
	if absf(global_position.x) > lim - margin or absf(global_position.z) > lim - margin:
		var fwd_desired := Vector3(-sin(desired_yaw), 0.0, -cos(desired_yaw))
		var moving_out := (global_position.x > lim - margin and fwd_desired.x > 0.0) \
				or (global_position.x < -(lim - margin) and fwd_desired.x < 0.0) \
				or (global_position.z > lim - margin and fwd_desired.z > 0.0) \
				or (global_position.z < -(lim - margin) and fwd_desired.z < 0.0)
		if moving_out:
			var inward := Vector3(-global_position.x, 0.0, -global_position.z)
			if inward.length_squared() > 0.01:
				desired_yaw = lerp_angle(desired_yaw,
						atan2(-inward.x, -inward.z), 0.72)

	var yaw_diff := angle_difference(rotation.y, desired_yaw)
	var prev_yaw := rotation.y
	rotation.y = lerp_angle(rotation.y, desired_yaw,
			clampf(delta * _turn_rate, 0.0, 1.0))
	_yaw_vel = angle_difference(prev_yaw, rotation.y) / maxf(delta, 0.001)
	_steer_angle = clampf(yaw_diff * 0.65, -0.46, 0.46)
	rotation.z = lerpf(rotation.z,
			clampf(-yaw_diff * 0.45, -0.40, 0.40), clampf(delta * 3.0, 0.0, 1.0))
	rotation.x = lerpf(rotation.x, 0.0, clampf(delta * 2.8, 0.0, 1.0))

	var speed := move_speed * _damage_speed_mult * speed_boost
	_step = speed * delta
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	if forward.length_squared() > 0.001:
		global_position = _air_route_step(forward.normalized(), _step)
	_enforce_map_bounds()


func _shahed_target_armed() -> bool:
	if not hostile or is_destroyed or _combat_disabled():
		return false
	if _drone == null or not is_instance_valid(_drone):
		var level := _find_level_scene()
		if level != null:
			_drone = level.get_node_or_null("Drone") as Node3D
	if _drone == null or not is_instance_valid(_drone):
		return false
	var controller = _drone.get("flight_controller")
	return controller != null and bool(controller.state_armed)


func _update_shahed_attack_state(delta: float) -> void:
	if not _shahed_target_armed():
		_shahed_phase = ShahedPhase.PATROL
		_shahed_phase_timer = 0.0
		_shahed_attack_cooldown = 0.0
		_shahed_attack_resolved = false
		return
	var to_target := _drone.global_position - global_position
	var flat_to_target := Vector3(to_target.x, 0.0, to_target.z)
	var distance := flat_to_target.length()
	match _shahed_phase:
		ShahedPhase.PATROL:
			_shahed_attack_cooldown = maxf(_shahed_attack_cooldown - delta, 0.0)
			if distance <= SHAHED_ACQUIRE_RANGE and _shahed_attack_cooldown <= 0.0:
				_shahed_phase = ShahedPhase.APPROACH
				_shahed_phase_timer = 0.0
		ShahedPhase.APPROACH:
			_shahed_phase_timer += delta
			if distance > SHAHED_BREAK_OFF_RANGE:
				_shahed_phase = ShahedPhase.PATROL
				_shahed_attack_cooldown = 0.8
			elif distance <= SHAHED_DIVE_RANGE:
				var aim := _shahed_aim_position()
				var to_aim := aim - global_position
				to_aim.y = 0.0
				if to_aim.length_squared() > 0.01:
					var aim_yaw := atan2(-to_aim.x, -to_aim.z)
					var aligned := absf(angle_difference(rotation.y, aim_yaw)) <= deg_to_rad(52.0)
					if not aligned and distance > 36.0:
						return
					_shahed_dive_yaw = aim_yaw
				else:
					_shahed_dive_yaw = rotation.y
				_shahed_phase = ShahedPhase.DIVE
				_shahed_phase_timer = 0.0
				_shahed_attack_resolved = false
				_shahed_dive_start_position = global_position
		ShahedPhase.DIVE:
			_shahed_phase_timer += delta
			if distance > SHAHED_BREAK_OFF_RANGE or _shahed_phase_timer > SHAHED_DIVE_PASS_TIMEOUT:
				_shahed_begin_overshoot()
		ShahedPhase.OVERSHOOT:
			_shahed_phase_timer += delta
			if _shahed_phase_timer >= SHAHED_RECOVERY_TIME:
				_shahed_phase = ShahedPhase.PATROL
				_shahed_phase_timer = 0.0
				_shahed_attack_cooldown = 1.2


func _shahed_aim_position() -> Vector3:
	if _drone == null or not is_instance_valid(_drone):
		return global_position
	var target_pos := _drone.global_position
	var target_velocity := Vector3.ZERO
	if _drone is RigidBody3D:
		target_velocity = (_drone as RigidBody3D).linear_velocity
	else:
		var velocity_value = _drone.get("linear_velocity")
		if velocity_value is Vector3:
			target_velocity = velocity_value
	var lead := clampf(global_position.distance_to(target_pos) / maxf(move_speed, 1.0),
			0.15, 0.85)
	return target_pos + target_velocity * lead


func _shahed_check_attack_pass() -> void:
	if _shahed_phase != ShahedPhase.DIVE or _shahed_attack_resolved \
			or not _shahed_target_armed():
		return
	var to_target := _drone.global_position - global_position
	var flat_to_target := Vector3(to_target.x, 0.0, to_target.z)
	var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	var horizontal_distance := flat_to_target.length()
	var dive_travel := global_position.distance_to(_shahed_dive_start_position)
	var passed_target := flat_to_target.dot(forward) < -3.0 \
			and horizontal_distance < 30.0 and dive_travel > 10.0
	if global_position.distance_to(_drone.global_position) <= 9.5:
		_shahed_attack_resolved = true
		var level := _find_level_scene()
		var combat := level.get_node_or_null("CombatSystem") if level != null else null
		if combat != null and combat.has_method("damage_drone"):
			var damage := 36.0
			if Global.difficulty == Global.Difficulty.RECRUIT:
				damage = 25.0
			elif Global.difficulty == Global.Difficulty.ACE:
				damage = 46.0
			combat.call("damage_drone", damage, _drone.global_position, global_position)
		if get_parent() != null:
			ExplosionScript.spawn(get_parent(), global_position, 6.0, 0.0)
		if OS.has_environment("DRONE_SHAHED_DEBUG"):
			print("[SHAHED] proximity warhead hit at ", global_position)
		_shahed_begin_overshoot()
	elif passed_target or _shahed_phase_timer >= SHAHED_DIVE_PASS_TIMEOUT:
		if OS.has_environment("DRONE_SHAHED_DEBUG"):
			print("[SHAHED] attack pass missed; re-attack after recovery")
		_shahed_begin_overshoot()


func _shahed_begin_overshoot() -> void:
	_shahed_phase = ShahedPhase.OVERSHOOT
	_shahed_phase_timer = 0.0
	_shahed_recovery_yaw = rotation.y
	_shahed_attack_cooldown = SHAHED_RECOVERY_TIME + 1.2
	_shahed_attack_resolved = true


## Kinematic vehicles are moved by direct position writes, so physics colliders
## cannot stop them.  Push a candidate position out of the one-time analytic
## structure AABBs registered by the terrain/prop builders.  Only structures
## taller than the vehicle matter, so aircraft above a roof fly over it.
func _avoid_structures(pos: Vector3, pad: float = 3.0) -> Vector3:
	# Ground units already avoid solid bases through _is_path_blocked's rays and
	# the hero-hall AABB.  Applying the upper-mesh exclusions to them would only
	# create new dead ends, so these zones are air-only.
	if not _is_air():
		return pos
	var exclusions: Array[Dictionary] = TerrainQueryScript.structure_exclusions()
	if exclusions.is_empty():
		return pos
	var out := pos
	for e in exclusions:
		var center: Vector2 = e.get("center", Vector2.ZERO)
		var half: Vector2 = e.get("half", Vector2.ZERO)
		var top := float(e.get("top", 0.0))
		if out.y > top + 4.0:
			continue
		var hx := half.x + pad
		var hz := half.y + pad
		var dx := out.x - center.x
		var dz := out.z - center.y
		if absf(dx) >= hx or absf(dz) >= hz:
			continue
		# Slide out along the shallower penetration axis.
		if hx - absf(dx) < hz - absf(dz):
			out.x = center.x + (hx if dx >= 0.0 else -hx)
		else:
			out.z = center.y + (hz if dz >= 0.0 else -hz)
	return out


## Air route movement with tangential sliding: if the direct step would enter a
## large structure, try a few shallow detours before falling back to push-out.
## This keeps aircraft moving past a hall instead of freezing against its wall.
func _air_route_step(forward: Vector3, step: float,
		check_water: bool = false) -> Vector3:
	var direct := global_position + forward * step
	var fixed := _avoid_structures(direct)
	if (fixed - direct).length_squared() < 0.01 \
			and (not check_water or not _is_water_hazard(direct.x, direct.z)):
		return direct
	for deg in [32.0, -32.0, 62.0, -62.0, 88.0, -88.0, 120.0, -120.0]:
		var dir := forward.rotated(Vector3.UP, deg_to_rad(deg))
		var cand := global_position + dir * step
		if check_water and _is_water_hazard(cand.x, cand.z):
			continue
		var cand_fixed := _avoid_structures(cand)
		if (cand_fixed - cand).length_squared() < 0.01:
			return cand
	return fixed


## Highest safe altitude over large structures near this position.  The arched
## hero-hall roof peaks well above the flat roof_height metadata, so a generous
## margin is intentional.
func _structure_ceiling(pos: Vector3) -> float:
	if not _is_air():
		return 0.0
	var best := 0.0
	for zone in TerrainQueryScript.structure_exclusions():
		var c: Vector2 = zone.get("center", Vector2.ZERO)
		var h: Vector2 = zone.get("half", Vector2.ZERO)
		if absf(pos.x - c.x) < h.x + 10.0 and absf(pos.z - c.y) < h.y + 10.0:
			best = maxf(best, float(zone.get("top", 0.0)) + 12.0)
	return best


func _inside_solid_site(level: Node, x: float, z: float, pad: float) -> bool:
	if _front and level.has_method("_heavy_footprint"):
		return level._heavy_footprint(x, z, pad)
	return level._in_building_footprint(x, z, pad)


func _is_flat_collider(collider: Object) -> bool:
	if _front and collider is StaticBody3D and collider.has_meta(&"field_mesh"):
		return true
	if collider == null or not (collider is CollisionObject3D):
		return false
	var cnode := collider as Node
	var nm := String(cnode.name) if cnode != null else ""
	var pnm := String(cnode.get_parent().name) if (cnode != null and cnode.get_parent() != null) else ""
	for suffix in ["COL__M_Ground", "COL__M_Tarmac", "DEC__M_Tarmac",
			"DEC__M_FarConc", "COL__M_Paint", "DEC__M_Paint",
			"COL__M_Yellow", "COL__M_Glass",
			"ApronAndRunway", "AirportBasePlane", "AirportSpawnPadCol",
			"BedrockFloor", "OuterRuinsGround", "OuterPerimeterRoadsCol"]:
		if nm.contains(suffix) or pnm.contains(suffix):
			return true
	return false


func _corridor_exclusions() -> Array[RID]:
	var now := Time.get_ticks_msec()
	if now - _shared_excl_at_ms < 250 and not _shared_excl.is_empty():
		return _shared_excl
	_shared_excl_at_ms = now
	_shared_excl.clear()
	_shared_excl.append(get_rid())
	if _drone is CollisionObject3D:
		_shared_excl.append((_drone as CollisionObject3D).get_rid())
	# Other vehicles are NOT excluded: corridor/path probes must see them
	# as obstacles so units steer around each other instead of driving
	# straight through one another.
	return _shared_excl


## Fraction of the look-ahead corridor that is free (1.0 = completely clear).
## One oriented box query per candidate heading is enough to "see" walls and
## debris tens of metres before the chassis reaches them.
func _corridor_clearance(dir: Vector3, distance: float) -> float:
	var world := get_world_3d()
	if world == null or world.direct_space_state == null \
			or dir.length_squared() < 0.01:
		return 1.0
	var dnorm := dir.normalized()
	var right := dnorm.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var half_w := maxf(_model_box().x * 0.5, 1.2) + 1.2
	var y_off := 1.4 if not _is_air() else 0.0
	_corridor_ray_q.collision_mask = 1
	_corridor_ray_q.collide_with_areas = false
	_corridor_ray_q.exclude = _corridor_exclusions()
	var space := world.direct_space_state
	var clear := 1.0
	_corridor_lat[0] = 0.0
	_corridor_lat[1] = -half_w
	_corridor_lat[2] = half_w
	var end_gy := _ground_y(global_position.x + dnorm.x * distance, global_position.z + dnorm.z * distance) if not _is_air() else global_position.y
	for lat: float in _corridor_lat:
		var ray_from := Vector3(global_position.x, global_position.y + y_off, global_position.z) + right * lat
		var ray_to := Vector3(global_position.x + dnorm.x * distance, end_gy + y_off, global_position.z + dnorm.z * distance) + right * lat
		_corridor_ray_q.from = ray_from
		_corridor_ray_q.to = ray_to
		var hit := space.intersect_ray(_corridor_ray_q)
		if hit.is_empty() or _is_flat_collider(hit.get("collider")):
			continue
		var hn: Vector3 = hit.get("normal", Vector3.UP)
		if absf(hn.y) >= 0.68:
			continue
		var hp: Vector3 = hit.get("position", ray_to)
		var along := (hp - ray_from).dot(dnorm)
		clear = minf(clear, clampf(along / maxf(distance, 0.01), 0.0, 1.0))
	return clear


func _update_predictive_corridor(delta: float, desired_yaw: float, speed: float,
		goal_dir: Vector3, is_escort: bool) -> void:
	_corridor_cd -= delta
	if _corridor_cd > 0.0 or speed < 1.0:
		return
	var mobile := _is_mobile_target_platform()
	_corridor_cd = 0.34 if mobile else 0.25
	var look := clampf(speed * (2.0 if is_escort else 1.5), 18.0, 44.0)
	var offsets := [0.0, 0.45, -0.45] if mobile \
			else [0.0, 0.32, -0.32, 0.68, -0.68]
	var best_yaw := desired_yaw
	var best_score := -1.0e9
	var best_clear := 1.0
	_corridor_direct_clear = 1.0
	for off in offsets:
		var yaw := desired_yaw + float(off)
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var clear := _corridor_clearance(dir, look)
		if absf(float(off)) < 0.01:
			_corridor_direct_clear = clear
		var score := clear * 2.8 + dir.dot(goal_dir) * 1.0 - absf(float(off)) * 0.6
		if score > best_score:
			best_score = score
			best_yaw = yaw
			best_clear = clear
	_corridor_yaw = best_yaw
	_corridor_speed = clampf(best_clear * 1.35, 0.45, 1.0)


func _is_path_blocked(forward: Vector3, dist: float) -> bool:
	# Cast past the front bumper rather than only from the center of the chassis.
	var probe_dist := maxf(dist, _half_len + 1.8)
	var end_x := global_position.x + forward.x * probe_dist
	var end_z := global_position.z + forward.z * probe_dist
	# Treat open water the same as a wall so whisker steering turns away before
	# the chassis reaches it.
	if not _is_air() and _is_water_hazard(end_x, end_z):
		return true
	# Hero Hall bounding box hard avoidance: vehicles must NEVER drive through or clip factory hall walls
	var map := _frontline_map()
	if map != "":
		var site: Dictionary = TerrainQueryScript.hall_site(map)
		if not site.is_empty():
			var hc: Vector2 = site["center"]
			var hh: Vector2 = site["half"]
			if absf(end_x - hc.x) < hh.x + 3.0 and absf(end_z - hc.y) < hh.y + 3.0:
				var to_center := Vector2(end_x - hc.x, end_z - hc.y)
				_last_obstacle_normal = Vector3(to_center.x, 0.0, to_center.y).normalized()
				return true
	for zone in TerrainQueryScript.structure_exclusions():
		var zc: Vector2 = zone.get("center", Vector2.ZERO)
		var zh: Vector2 = zone.get("half", Vector2.ZERO)
		if absf(end_x - zc.x) < zh.x + 3.0 \
				and absf(end_z - zc.y) < zh.y + 3.0:
			var away := Vector2(end_x - zc.x, end_z - zc.y)
			_last_obstacle_normal = Vector3(away.x, 0.0, away.y).normalized()
			return true
	# Respect building footprints on ALL maps using actual lateral half-width.
	# If already inside the margin, allow headings that exit cleanly outward.
	if not _is_air() and is_inside_tree():
		var cur_lvl := _find_level_scene()
		if cur_lvl != null and cur_lvl.has_method("_in_building_footprint"):
			var bpad := maxf(_model_box().x * 0.50, 2.2)
			var cur_in := _inside_solid_site(cur_lvl, global_position.x, global_position.z, bpad)
			if cur_in:
				var exit_x := global_position.x + forward.x * (probe_dist + 4.5)
				var exit_z := global_position.z + forward.z * (probe_dist + 4.5)
				if _inside_solid_site(cur_lvl, exit_x, exit_z, bpad):
					_last_obstacle_normal = -forward.normalized()
					return true
			else:
				for step_f in [0.35, 0.70, 1.0]:
					var tp: Vector3 = global_position + forward * (probe_dist * float(step_f))
					if _inside_solid_site(cur_lvl, tp.x, tp.z, bpad):
						_last_obstacle_normal = -forward.normalized()
						return true

	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false

	# Slope-follow terrain height at the probe endpoint so uphill hills never
	# false-trigger horizontal bumper rays, while steep cliffs still block.
	var end_gy := global_position.y
	if not _is_air():
		var t_end := _terrain_ground(end_x, end_z)
		if not t_end.is_empty():
			end_gy = float(t_end["y"])
			if map == "lis_forest_freestyle" and absf(end_gy - global_position.y) > maxf(2.6, probe_dist * 0.52):
				_last_obstacle_normal = -forward.normalized()
				return true

	var right_dir := Vector3(forward.z, 0.0, -forward.x).normalized()
	var half_w := maxf(_model_box().x * 0.44, 1.1)

	_path_origins[0] = Vector3(global_position.x, 0.0, global_position.z)
	_path_origins[1] = _path_origins[0] + right_dir * half_w
	_path_origins[2] = _path_origins[0] - right_dir * half_w
	_path_ray_q.collision_mask = 0xFFFFFFFF
	_path_ray_q.exclude = _corridor_exclusions()

	for origin in _path_origins:
		for h_above: float in [0.95, 1.65, 2.35]:
			_path_ray_q.from = Vector3(origin.x, global_position.y + h_above, origin.z)
			_path_ray_q.to = Vector3(origin.x + forward.x * probe_dist, end_gy + h_above, origin.z + forward.z * probe_dist)
			var hit := space.intersect_ray(_path_ray_q)
			if not hit.is_empty():
				if _is_flat_collider(hit.get("collider")):
					continue
				var n: Vector3 = hit.get("normal", Vector3.UP)
				# Use absf(n.y) because double-sided ConcavePolygonShape3D terrain
				# can return inverted backface normals (ny ≈ -0.95) on walkable ground.
				if absf(n.y) < 0.68:
					_last_obstacle_normal = n
					return true
	return false


func _escape_building_overlap() -> void:
	if _is_air() or not is_inside_tree():
		return
	var cur_lvl := get_tree().current_scene
	if cur_lvl == null or not cur_lvl.has_method("_in_building_footprint"):
		return
	if _inside_solid_site(cur_lvl, global_position.x, global_position.z, 2.0):
		if cur_lvl.has_method("_find_dry_spot"):
			var clear_pt: Vector2 = cur_lvl.call("_find_dry_spot", global_position.x, global_position.z)
			global_position.x = clear_pt.x
			global_position.z = clear_pt.y


func _update_halt(delta: float) -> void:
	if kind == Kind.HELI or kind == Kind.SHAHED or kind == Kind.TRUCK or halt_interval <= 0.0:
		_halt_left = 0.0
		return
	if _halt_left > 0.0:
		_halt_left -= delta
		return
	_halt_cd -= delta
	if _halt_cd <= 0.0:
		_halt_left = halt_duration * randf_range(0.75, 1.3)
		_halt_cd = halt_interval * randf_range(0.75, 1.25)


func _update_height(delta: float) -> void:
	if not _is_air() and (Engine.get_physics_frames() + abs(get_instance_id())) % 15 == 0:
		_escape_building_overlap()
	var gy := _ground
	var n := _ground_normal
	var t_info := _terrain_ground(global_position.x, global_position.z)
	if not t_info.is_empty():
		gy = float(t_info["y"])
		n = t_info["normal"]
	elif (Engine.get_physics_frames() + abs(get_instance_id())) % 3 == 0:
		var info := _sample_ground(global_position.x, global_position.z)
		gy = float(info["y"])
		n = info["normal"]
	if _is_air():
		var target_y := gy + cruise_height
		# Arched hall roofs peak above the flat roof_height metadata.  Climb
		# clear of every large structure while over its footprint so aircraft
		# never cut through the visible mesh (the player keeps the flyable
		# interior — this applies to AI vehicles only).
		var ceiling := _structure_ceiling(global_position)
		if ceiling > 0.0:
			target_y = maxf(target_y, ceiling)
			if global_position.y < ceiling:
				# Snap instead of lerping: a slow climb would itself cross the roof.
				global_position.y = ceiling
				return
		global_position.y = lerpf(global_position.y, target_y,
				clampf(delta * 2.0, 0.0, 1.0))
	else:
		# Strictly clamp ground vehicles to the terrain surface so they never float.
		_ground = lerpf(_ground, gy, clampf(delta * 18.0, 0.0, 1.0))
		_susp_bump_phase += delta * (3.5 + _engine_speed * 1.1)
		var spd_ratio := clampf(_engine_speed / maxf(move_speed, 1.0), 0.0, 1.0)
		var heave := sin(_susp_bump_phase) * 0.014 * spd_ratio
		global_position.y = _ground + heave
		_ground_normal = _ground_normal.lerp(n, clampf(delta * 8.0, 0.0, 1.0)).normalized()
		# Realistic suspension pitch (squat on accel, dive on braking) & cornering body roll.
		var raw_accel := (_engine_speed - _prev_speed) / maxf(delta, 0.004)
		_prev_speed = _engine_speed
		_smooth_accel = lerpf(_smooth_accel, clampf(raw_accel, -14.0, 14.0), clampf(delta * 5.5, 0.0, 1.0))
		var wheeled := kind == Kind.TRUCK or kind == Kind.APC
		var pitch_gain := 0.011 if wheeled else 0.008
		var max_pitch := 0.095 if wheeled else 0.072
		var roll_gain := 0.013 if wheeled else 0.0085
		var max_roll := 0.115 if wheeled else 0.068
		var t_dyn_pitch := clampf(-_smooth_accel * pitch_gain, -max_pitch, max_pitch)
		var t_dyn_roll := clampf(_yaw_vel * _engine_speed * roll_gain, -max_roll, max_roll)
		_dyn_pitch = lerpf(_dyn_pitch, t_dyn_pitch, clampf(delta * 6.5, 0.0, 1.0))
		_dyn_roll = lerpf(_dyn_roll, t_dyn_roll, clampf(delta * 6.5, 0.0, 1.0))
		_susp_pitch = move_toward(_susp_pitch, 0.0, delta * 0.22)
		_susp_roll = move_toward(_susp_roll, 0.0, delta * 0.18)
		var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
		var target_pitch := clampf(asin(clampf(fwd.dot(_ground_normal), -0.35, 0.35)) + _dyn_pitch + _susp_pitch, -0.32, 0.32)
		var target_roll := clampf(-asin(clampf(right.dot(_ground_normal), -0.35, 0.35)) + _dyn_roll + _susp_roll, -0.26, 0.26)
		rotation.x = lerpf(rotation.x, target_pitch, clampf(delta * 8.5, 0.0, 1.0))
		rotation.z = lerpf(rotation.z, target_roll, clampf(delta * 8.5, 0.0, 1.0))


func _animate(delta: float) -> void:
	var belt_speed := _step / delta if _visuals else _engine_speed
	var spin := _step / maxf(_wheel_radius, 0.28)
	for wheel in _wheels:
		wheel.rotation.x += spin
	for fw in _front_wheels:
		fw.rotation.y = lerpf(fw.rotation.y, _steer_angle, clampf(delta * 8.5, 0.0, 1.0))
	if absf(_step) <= 0.0001:
		_steer_angle = move_toward(_steer_angle, 0.0, delta * 2.5)
		_yaw_vel = move_toward(_yaw_vel, 0.0, delta * 4.0)
	_step = 0.0
	if _dust != null:
		var model_shown := _vehicle_model != null and is_instance_valid(_vehicle_model) \
				and _vehicle_model.is_visible_in_tree() and _visual_lod == 0
		var dusty := not is_destroyed and model_shown and _engine_speed > 0.35
		_dust.emitting = dusty
		if dusty:
			var spd_n := clampf(_engine_speed / maxf(move_speed, 1.0), 0.0, 1.2)
			var intensity := clampf(spd_n * 0.85 + absf(_yaw_vel) * 0.35, 0.25, 1.15)
			_dust.scale_amount_min = 0.45 * intensity
			_dust.scale_amount_max = 1.55 * intensity
			_dust.initial_velocity_max = lerpf(1.6, 4.2, clampf(intensity, 0.0, 1.0))
	for i in range(_track_mats.size()):
		var mat := _track_mats[i]
		if mat != null:
			var side_sign := -1.0 if i == 0 else 1.0
			var track_v := belt_speed + side_sign * _yaw_vel * 1.35
			var off: Vector3 = mat.uv1_offset
			off.x = fposmod(off.x - track_v * delta * 0.7, 1.0)
			off.y = fposmod(off.y - track_v * delta * 0.9, 1.0)
			mat.uv1_offset = off
	if _barrel != null:
		_barrel_recoil = move_toward(_barrel_recoil, 0.0, delta * 3.8)
		var recoil_dist := 0.28 if kind == Kind.TANK else 0.12
		_barrel.position.z = _barrel_rest_z + _barrel_recoil * recoil_dist
	if _rotor != null:
		_rotor.rotation.y += delta * 30.0
	if _tail_rotor != null:
		_tail_rotor.rotation.x += delta * 45.0
	if _pusher_prop != null:
		_pusher_prop.rotation.y += delta * PUSHER_SPIN
	if _radar != null:
		_radar.rotation.y += delta * _radar_spin


func _aim_turret(delta: float) -> void:
	if _turret == null:
		return
	var before := _turret.rotation.y
	var aim_pos := Vector3.ZERO
	var has_aim := false
	if ai_target != null and is_instance_valid(ai_target) \
			and not (ai_target.get("is_destroyed") == true):
		aim_pos = ai_target.global_position + Vector3.UP * 0.9
		has_aim = true
	elif _drone != null and is_instance_valid(_drone) \
			and (track_drone or _engaging or (hostile and _player_dist <= maxf(fire_range * 1.45, 110.0))):
		aim_pos = _drone.global_position
		has_aim = true
	if has_aim:
		var to := aim_pos - global_position
		var flat_to := Vector3(to.x, 0.0, to.z)
		if flat_to.length_squared() > 0.1:
			var world_yaw := atan2(-flat_to.x, -flat_to.z)
			var traverse_spd := 3.6 if (variant == "spaag" or kind == Kind.APC or kind == Kind.TRUCK) \
					else (3.0 if kind == Kind.BMP else 2.2)
			_turret.rotation.y = lerp_angle(_turret.rotation.y,
					world_yaw - rotation.y, clampf(delta * traverse_spd, 0.0, 1.0))
			if _barrel != null:
				var desired_elev := clampf(atan2(to.y - _muzzle_height, flat_to.length()), -0.12, 0.82)
				_barrel.rotation.x = lerp_angle(_barrel.rotation.x, desired_elev, clampf(delta * 4.5, 0.0, 1.0))
		_turret_servo_audio(before, delta)
		return
	var scan := sin(_scan_phase * 0.44) * 0.35 if _visuals else 0.0
	_turret.rotation.y = lerp_angle(_turret.rotation.y, scan,
			clampf(delta * 2.0, 0.0, 1.0))
	if _barrel != null:
		_barrel.rotation.x = lerp_angle(_barrel.rotation.x, 0.0, clampf(delta * 3.0, 0.0, 1.0))
	_turret_servo_audio(before, delta)


## A brief electric whine when a heavy turret traverses; silent while parked.
func _turret_servo_audio(before: float, delta: float) -> void:
	if kind != Kind.TANK and kind != Kind.BMP and kind != Kind.SAM:
		return
	_servo_cd -= delta
	if _servo_cd > 0.0:
		return
	if absf(_turret.rotation.y - before) < 0.004:
		return
	_servo_cd = 1.5
	CombatSfxScript.play_servo(get_parent(), _turret.global_position, -19.0)
	_route_last_sfx_bus(get_parent(), &"Combat")


func _apply_downwash(delta: float) -> void:
	_downwash_sfx_cd = maxf(_downwash_sfx_cd - delta, 0.0)
	if not hostile or is_destroyed or _combat_disabled():
		return
	if _drone == null or not is_instance_valid(_drone):
		return
	var body := _drone as Drone
	if body == null:
		return
	var fc = _drone.get("flight_controller")
	if fc == null or not bool(fc.state_armed):
		return
	var to := _drone.global_position - global_position
	if to.y > 2.0 or to.y < -16.0:
		return
	var flat := Vector2(to.x, to.z).length()
	if flat > downwash_radius:
		return
	var falloff := 1.0 - flat / downwash_radius
	var outward := Vector3(to.x, 0.0, to.z)
	if outward.length_squared() > 0.01:
		outward = outward.normalized()
	var force := Vector3.DOWN * downwash_strength * falloff \
			+ outward * downwash_strength * falloff * 0.35
	body.apply_external_force(force)
	if falloff > 0.15 and _downwash_sfx_cd <= 0.0 and get_parent() != null:
		_downwash_sfx_cd = 0.85
		CombatSfxScript.play_air_brake(get_parent(), _drone.global_position, lerpf(-16.0, -5.0, falloff))


# ------------------------------------------------------------------ combat
func _combat_engage(delta: float) -> void:
	_engaging = false
	# Re-evaluated from scratch every tick.  Leaving a stale `true` here used to
	# freeze a BMP/SAM permanently once the player disarmed or flew out of the
	# branch that clears it.
	_retreating = false
	if ai_vs_ai:
		_chaos_engage(delta)
		return
	if not hostile or is_destroyed or _combat_disabled():
		return
	if _smoke_cd > 0.0:
		_smoke_cd = maxf(_smoke_cd - delta, 0.0)
	if variant == "ew_truck":
		_sync_mobile_ew()
	if _spawn_fire_grace_active():
		_mlrs_remaining = 0
		return
	if variant == "mlrs":
		_update_mlrs_salvo(delta)
		return
	if kind == Kind.SHAHED or (kind == Kind.TRUCK and (fire_range <= 0.0 or variant == "ew_truck")):
		# Recon UAVs still sweep & report radar detections to BattlefieldDirector
		if variant == "recon_uav" and _drone != null and is_instance_valid(_drone):
			_radar_report_cd -= delta
			if _radar_report_cd <= 0.0 and global_position.distance_to(_drone.global_position) <= 280.0:
				_radar_report_cd = 0.65
				var dir_r := BattlefieldDirectorScript.find_in_tree(self)
				if dir_r != null:
					var d_vel := (_drone as RigidBody3D).linear_velocity if _drone is RigidBody3D else Vector3.ZERO
					dir_r.report_radar_detection(self, _drone.global_position, d_vel, 0.92)
		return
	_net_cooldown = maxf(0.0, _net_cooldown - delta)
	_fire_cd -= delta
	if _drone == null or not is_instance_valid(_drone):
		var lvl := _find_level_scene()
		if lvl != null:
			_drone = lvl.get_node_or_null("Drone") as Node3D
	var muzzle := _muzzle_world()
	var fc = _drone.get("flight_controller") if (_drone != null and is_instance_valid(_drone)) else null
	var drone_armed := fc != null and bool(fc.state_armed)
	var drone_dist := muzzle.distance_to(_drone.global_position) if (_drone != null and is_instance_valid(_drone)) else 1e9
	if _drone != null and is_instance_valid(_drone):
		_player_dist = global_position.distance_to(_drone.global_position)
	else:
		_player_dist = 1e9
	var convoy: Node3D = null
	if _player_dist <= 320.0:
		convoy = _find_escort_convoy_target()
	var convoy_dist := muzzle.distance_to(convoy.global_position) if convoy != null else 1e9
	if convoy != null and convoy_dist <= fire_range and convoy_dist >= 3.0 \
			and (not drone_armed or drone_dist > fire_range or convoy_dist < drone_dist * 0.65):
		if _engage_convoy_target(convoy, muzzle):
			return
	ai_target = null
	if not drone_armed:
		return
	var to := _drone.global_position - muzzle
	var dist := drone_dist
	var director := BattlefieldDirectorScript.find_in_tree(self)
	var optics_dead: bool = _armor_hitbox != null and bool(_armor_hitbox.optics_destroyed)
	# Radar-equipped units broadcast target handoff to all allied AA/infantry
	var is_radar_unit := (kind == Kind.SAM or variant == "spaag" or variant == "recon_uav")
	if is_radar_unit and not optics_dead and dist <= maxf(fire_range * 1.55, 220.0):
		_radar_report_cd -= delta
		if _radar_report_cd <= 0.0 and director != null:
			_radar_report_cd = 0.55
			var d_vel := (_drone as RigidBody3D).linear_velocity if _drone is RigidBody3D else Vector3.ZERO
			director.report_radar_detection(self, _drone.global_position, d_vel, 1.0)
	# Non-radar armored vehicles gain cued detection range from friendly radar handoff
	var eff_fire_range := fire_range
	if optics_dead:
		eff_fire_range *= 0.60
	elif director != null:
		var cue := director.query_shared_target(global_position)
		if not cue.is_empty():
			eff_fire_range *= float(cue.get("range_mult", 1.18))
	# Pop tactical smoke screen if an armed strike drone dives close
	if dist < 44.0 and _smoke_charges > 0 and _smoke_cd <= 0.0 and _drone is RigidBody3D:
		var closing_spd := -((_drone as RigidBody3D).linear_velocity.dot(to.normalized()))
		if closing_spd > 12.0:
			try_deploy_smoke_screen()
	_retreat_step = 0.0
	if dist > eff_fire_range or dist < 3.0:
		_retreating = false
		return
	_retreating = false
	if _retreat_blocked_cd > 0.0:
		_retreat_blocked_cd = maxf(0.0, _retreat_blocked_cd - delta)
	# Engagement profiles: SAM and BMP hold distance instead of letting the
	# drone close in; the helicopter orbits the target with lateral strafes.
	if kind == Kind.SAM or kind == Kind.BMP or kind == Kind.APC:
		var keep_ratio := 0.35 if kind == Kind.SAM or kind == Kind.BMP else 0.45
		var keep := fire_range * keep_ratio
		if dist < keep and _retreat_blocked_cd <= 0.0:
			var away := global_position - _drone.global_position
			away.y = 0.0
			if away.length_squared() < 0.01:
				away = -global_transform.basis.z
			var base_dir := away.normalized()
			var lim := _arena_limit()
			var retreat_angles := [0.0, 36.0, -36.0, 72.0, -72.0, 108.0, -108.0] if _avoid_side >= 0.0 \
					else [0.0, -36.0, 36.0, -72.0, 72.0, -108.0, 108.0]
			var moved_retreat := false
			for ang_deg: float in retreat_angles:
				var dir := base_dir.rotated(Vector3.UP, deg_to_rad(ang_deg)).normalized()
				var step_pos := global_position + dir * move_speed * 0.58 * delta
				if absf(step_pos.x) <= lim and absf(step_pos.z) <= lim \
						and not _is_water_hazard(step_pos.x, step_pos.z) \
						and not _is_path_blocked(dir, 2.4):
					_retreating = true
					_retreat_step = step_pos.distance_to(global_position)
					if absf(ang_deg) > 1.0:
						_avoid_side = 1.0 if ang_deg > 0.0 else -1.0
					rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z),
							clampf(delta * 3.5, 0.0, 1.0))
					global_position = step_pos
					moved_retreat = true
					break
			if not moved_retreat:
				# Boxed in by walls/shoreline: resume normal route instead of jittering.
				_retreat_blocked_cd = 2.0
	elif kind == Kind.HELI:
		_orbit_phase += delta * 0.55
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length_squared() > 0.01:
			# Hold a firing orbit that a strike quad can actually close on.
			# The old 55%-of-range ring (77 m) combined with an uncapped lerp
			# made the helicopter outrun every player airframe, so the mission
			# could never be completed.  The move is now speed-limited.
			var ring_radius := minf(fire_range * 0.30, 42.0)
			var toward := -flat.normalized()
			var strafe_dir := Vector3(-toward.z, 0.0, toward.x) * sin(_orbit_phase) * 0.8
			var hold_pos := _drone.global_position + toward * ring_radius + strafe_dir * 10.0
			var lim := _arena_limit() - 6.0
			var pinned := absf(hold_pos.x) > lim or absf(hold_pos.z) > lim
			hold_pos.x = clampf(hold_pos.x, -lim, lim)
			hold_pos.z = clampf(hold_pos.z, -lim, lim)
			if pinned:
				hold_pos = hold_pos.lerp(
						Vector3(0.0, hold_pos.y, 0.0) + strafe_dir * 28.0, 0.35)
				hold_pos.x = clampf(hold_pos.x, -lim, lim)
				hold_pos.z = clampf(hold_pos.z, -lim, lim)
			hold_pos.y = global_position.y
			var to_hold := hold_pos - global_position
			var max_step := move_speed * 1.15 * delta
			if to_hold.length() > max_step:
				to_hold = to_hold.normalized() * max_step
			# The orbit target can land inside a hall/workshop; push the step
			# out of large structures so the helicopter never clips the mesh.
			global_position = _avoid_structures(global_position + to_hold)
	if _player_dist > 320.0:
		# Beyond the engagement bubble: no LOS ray, no group scans, no firing.
		_los_to_drone = false
		return
	if _los_cache_timer <= 0.0:
		_los_cache_timer = 0.25 if _player_dist < 160.0 else 0.8
		var world := get_world_3d()
		if world == null:
			return
		var space := world.direct_space_state
		if space == null:
			return
		var q := PhysicsRayQueryParameters3D.create(muzzle, _drone.global_position)
		q.collision_mask = 1
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		_los_to_drone = hit.is_empty() or hit.get("collider") == _drone
		if _los_to_drone and director != null and director.is_los_obscured_by_smoke(muzzle, _drone.global_position, false):
			_los_to_drone = false
	if not _los_to_drone:
		return
	if _net_cooldown <= 0.0 and dist <= 38.0 and not optics_dead and _armor_hitbox != null \
			and _armor_hitbox.has_cope_cage and not _armor_hitbox.cope_cage_breached:
		var level := _find_level_scene()
		var combat := level.get_node_or_null("CombatSystem") if level != null else null
		var start := global_position + Vector3.UP * (_armor_hitbox.hull_box.y + 0.5)
		if CaptureNet.launch(self, _drone as RigidBody3D, start, combat):
			_net_cooldown = 8.0
	_engaging = true
	if kind == Kind.HELI:
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length_squared() > 0.25:
			rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z),
					clampf(delta * 2.4, 0.0, 1.0))
			rotation.x = lerpf(rotation.x, 0.0, clampf(delta * 3.0, 0.0, 1.0))
			rotation.z = lerpf(rotation.z, 0.0, clampf(delta * 3.0, 0.0, 1.0))
	var aim_ready := true
	if kind == Kind.HELI:
		var flat_to := Vector3(to.x, 0.0, to.z)
		aim_ready = flat_to.length_squared() > 0.25 and -global_basis.z.normalized().dot(flat_to.normalized()) > 0.82
	if kind == Kind.SAM or kind == Kind.TANK or kind == Kind.BMP or kind == Kind.APC:
		var flat_aim := Vector3(to.x, 0.0, to.z)
		if flat_aim.length_squared() > 0.01:
			var world_aim := atan2(-flat_aim.x, -flat_aim.z)
			if _turret != null:
				var desired_local := wrapf(world_aim - rotation.y, -PI, PI)
				aim_ready = absf(angle_difference(_turret.rotation.y, desired_local)) <= 0.35
			else:
				if _waypoints.is_empty() or _halt_left > 0.0:
					rotation.y = lerp_angle(rotation.y, world_aim, clampf(delta * _turn_rate, 0.0, 1.0))
				aim_ready = absf(angle_difference(rotation.y, world_aim)) <= 0.55
	if aim_ready and _fire_cd <= 0.0:
		var lead := Vector3.ZERO
		if _drone is RigidBody3D:
			lead = (_drone as RigidBody3D).linear_velocity * (dist / tracer_speed) * 0.8
		_fire_at(_drone.global_position + lead, 1.85 if optics_dead else 1.0)


func _chaos_engage(delta: float) -> void:
	if is_destroyed or ai_target == null or not is_instance_valid(ai_target):
		return
	if ai_target.get("is_destroyed") == true:
		ai_target = null
		return
	_fire_cd -= delta
	var muzzle := _muzzle_world()
	var to := ai_target.global_position + Vector3.UP * 0.7 - muzzle
	var dist := to.length()
	if dist > fire_range or dist < 3.0:
		return
	# Direct line of sight only; the chaos battlefield is open ground.
	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return
	var q := PhysicsRayQueryParameters3D.create(muzzle,
			ai_target.global_position + Vector3.UP * 0.7)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.get("collider") != ai_target:
		return
	_engaging = true
	if _fire_cd <= 0.0:
		_fire_cd = fire_interval + randf_range(-0.2, 0.3)
		_fire_at_unit(ai_target)


func _find_escort_convoy_target() -> Node3D:
	if get_tree() == null or is_in_group("escort_convoy"):
		return null
	for node in _cached_group("escort_convoy"):
		var n := node as Node3D
		if n != null and is_instance_valid(n) and not (n.get("is_destroyed") == true):
			return n
	return null


func _engage_convoy_target(convoy: Node3D, muzzle: Vector3) -> bool:
	var aim := convoy.global_position + Vector3.UP * 1.1
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(muzzle, aim)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.get("collider") != convoy:
		return false
	ai_target = convoy
	_engaging = true
	_retreating = false
	if _fire_cd <= 0.0:
		_fire_cd = maxf(fire_interval * 1.45, 0.95) + randf_range(-0.10, 0.25)
		_fire_at_unit(convoy, 0.50)
	return true


func _fire_at_unit(target: Node3D, dmg_scale: float = 1.0) -> void:
	if target == null or not is_instance_valid(target):
		return
	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return
	var muzzle := _muzzle_world()
	var aim := target.global_position + Vector3.UP * 0.9
	var dir := (aim - muzzle).normalized()
	dir = (dir + Vector3(randf_range(-0.018, 0.018), randf_range(-0.018, 0.018),
			randf_range(-0.018, 0.018))).normalized()
	# Visual tracer (damage handled directly so AI-vs-AI works for every unit).
	TracerScript.fire_enemy(get_parent(), muzzle, dir, tracer_speed, 0.0, self, _ammo(), null, [])
	# Damage with the same falloff/aim model, applied directly.
	var q := PhysicsRayQueryParameters3D.create(muzzle, aim)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var collider = hit.get("collider")
		if collider == target and target.has_method("take_damage"):
			target.call("take_damage", tracer_damage * dmg_scale, hit.get("position"))
	_barrel_recoil = 1.0
	_susp_pitch = clampf(_susp_pitch + (0.045 if kind == Kind.TANK else 0.018), -0.08, 0.08)
	_weapon_report(muzzle, dir)


func _ammo() -> AATracer.Round:
	if variant == "spaag":
		return AATracer.Round.AUTOCANNON
	if variant == "mlrs" or kind == Kind.HELI:
		return AATracer.Round.ROCKET
	if kind == Kind.SAM:
		return AATracer.Round.MISSILE
	if kind == Kind.TANK:
		return AATracer.Round.SHELL
	if kind == Kind.TRUCK or variant == "mtsm":
		return AATracer.Round.MACHINE_GUN
	return AATracer.Round.AUTOCANNON


func _muzzle_world() -> Vector3:
	if kind == Kind.HELI:
		return to_global(Vector3(_launch_side * 2.85, 1.52, -2.3))
	if variant == "mlrs" and is_instance_valid(_mlrs_muzzle):
		return _mlrs_muzzle.global_position
	if kind == Kind.SAM and variant == "" and is_instance_valid(_turret):
		# Front end of an upper tube on the rotating launcher.
		return _turret.to_global(Vector3(_launch_side * 0.55, 1.12, -0.35)
				+ Vector3.DOWN.rotated(Vector3.RIGHT, deg_to_rad(62.0)) * 1.2)
	if variant == "btr8":
		# This single-piece carrier already includes the gun and its mount.
		return to_global(Vector3(-0.06, 2.92, -2.86))
	if _barrel != null and is_instance_valid(_barrel):
		var length := 1.45 if variant == "spaag" else 0.95
		if kind == Kind.TANK:
			length = TANK_BARREL_LENGTH
		elif kind == Kind.BMP:
			length = 1.65
		elif kind == Kind.APC and variant == "":
			length = 3.02
		elif kind == Kind.TRUCK and variant == "":
			length = 0.62
		return _barrel.to_global(Vector3.FORWARD * length)
	var forward := -global_transform.basis.z.normalized()
	return global_position + Vector3.UP * _muzzle_height + forward * (_half_len * 0.6)


func _weapon_report(pos: Vector3, fwd: Vector3) -> void:
	var ammo := _ammo()
	match ammo:
		AATracer.Round.ROCKET, AATracer.Round.MISSILE:
			_launch_side *= -1.0
			CombatSfxScript.play_rocket_launch(get_parent(), pos, -4.5)
		AATracer.Round.SHELL:
			CombatSfxScript.play_cannon(get_parent(), pos, -3.0)
		AATracer.Round.AUTOCANNON:
			CombatSfxScript.play_autocannon(get_parent(), pos, -5.5)
		_:
			CombatSfxScript.play_shot(get_parent(), pos, -7.0)
	_route_last_sfx_bus(get_parent(), &"Combat")
	if DisplayServer.get_name() == "headless":
		return
	var parent := get_parent()
	if parent == null:
		return
	if ammo == AATracer.Round.ROCKET or ammo == AATracer.Round.MISSILE:
		WeaponFxScript.spawn_world_muzzle_flash(parent, pos, fwd, 2.8, Color(1.0, 0.62, 0.22), true, 0.12)
	elif kind == Kind.TANK:
		ExplosionScript.spark_burst(parent, pos)
		WeaponFxScript.spawn_world_muzzle_flash(parent, pos, fwd, 3.6, Color(1.0, 0.68, 0.18), true, 0.14)
	elif ammo == AATracer.Round.AUTOCANNON:
		WeaponFxScript.spawn_world_muzzle_flash(parent, pos, fwd, 2.05, Color(1.0, 0.76, 0.26), true, 0.10)
	else:
		WeaponFxScript.spawn_world_muzzle_flash(parent, pos, fwd, 1.45, Color(1.0, 0.80, 0.30), true, 0.09)


func _fire_at(target: Vector3, cadence_mult: float = 1.0) -> void:
	var muzzle := _muzzle_world()
	var base_dir := (target - muzzle).normalized()
	var acc_scale := maxf(Global.get_difficulty_enemy_accuracy_scale(), 0.25)
	var ammo := _ammo()
	var powered := ammo == AATracer.Round.ROCKET or ammo == AATracer.Round.MISSILE
	var sp := (0.012 if powered else 0.032) / acc_scale
	var burst_cnt := 1
	if variant == "spaag":
		burst_cnt = 3
	elif ammo == AATracer.Round.AUTOCANNON or ammo == AATracer.Round.MACHINE_GUN:
		burst_cnt = 2
	# Fire just one round per tick. Each follow-up passes through the regular
	# armed, aim and cover checks again. Preserve damage and period per burst.
	var spacing := 0.055 if variant == "spaag" else 0.095
	_burst_index = (_burst_index + 1) % burst_cnt
	if _burst_index != 0:
		_fire_cd = spacing
		_los_cache_timer = 0.0
	else:
		var period := fire_interval * cadence_mult + randf_range(-0.12, 0.20)
		_fire_cd = maxf(spacing, period - spacing * (burst_cnt - 1))
	var dir := (base_dir + Vector3(randf_range(-sp, sp), randf_range(-sp, sp),
			randf_range(-sp, sp))).normalized()
	TracerScript.fire_enemy(get_parent(), muzzle, dir, tracer_speed, tracer_damage / burst_cnt,
			self, ammo, _drone as Drone)
	_barrel_recoil = 1.0
	_susp_pitch = clampf(_susp_pitch + (0.075 if kind == Kind.TANK else 0.025), -0.10, 0.10)
	_weapon_report(muzzle, dir)


func _spawn_fire_grace_active() -> bool:
	var level := _find_level_scene()
	var combat := level.get_node_or_null("CombatSystem") if level != null else null
	return combat != null and combat.has_method("is_spawn_protected") \
			and bool(combat.call("is_spawn_protected"))


func _combat_disabled() -> bool:
	for name in ["DRONE_AUTOTEST", "DRONE_AUTOTEST_COMBAT", "DRONE_FULLTEST", "DRONE_FLYTEST"]:
		if OS.has_environment(name):
			return true
	return false


func _find_level_scene() -> Node:
	var cur := get_parent()
	while cur != null:
		if cur.get("frontline_map") != null or cur.get_node_or_null("Drone") != null:
			return cur
		cur = cur.get_parent()
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	return null


func _is_air() -> bool:
	return kind == Kind.HELI or kind == Kind.SHAHED


func _arena_limit() -> float:
	var scene := _find_level_scene()
	if scene != null:
		if _is_air() and scene.get("MAP_AIR_SAFE") != null:
			return maxf(VEHICLE_AIR_BOUND, float(scene.get("MAP_AIR_SAFE")) - 10.0)
		if scene.get("MAP_GROUND_SAFE") != null:
			return maxf(VEHICLE_GROUND_BOUND, float(scene.get("MAP_GROUND_SAFE")) - 10.0)
	return VEHICLE_AIR_BOUND if _is_air() else VEHICLE_GROUND_BOUND


func _is_water_hazard(x: float, z: float) -> bool:
	if _is_air():
		return false
	if is_in_group("escort_convoy"):
		# The friendly escort truck is a heavy vehicle: shallow flood water is
		# just a puddle for it.  Treating water as solid used to freeze the
		# mission on village/wetlands, where dry corridors barely exist.
		return false
	var fmap := _frontline_map()
	if fmap.is_empty() or fmap == "airport" or fmap == "ruins":
		return false
	if fmap == "lis_forest_freestyle":
		return TerrainQueryScript.forest_is_water(x, z, _ground_y(x, z))
	var h := TerrainQueryScript.height_at(fmap, x, z)
	if fmap == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var on_canal_bridge := (absf(x + 110.0) < 10.5 or absf(x - 110.0) < 10.5) \
				and absf(z - canal_z) < 25.0
		if on_canal_bridge:
			return false
		var canal_wl := TerrainQueryScript.water_level(fmap)
		return canal_wl > -100.0 and h < canal_wl + 0.35
	if fmap == "industrial":
		var on_bridge := absf(x) < 18.0
		var riv_z := -170.0 + 10.0 * sin(x * 0.015)
		if not on_bridge and absf(z - riv_z) < 15.0 and h < -1.85:
			return true
	var wl := TerrainQueryScript.water_level(fmap)
	if wl < -100.0:
		return false
	var depth_pad := 0.38
	return h < wl + depth_pad


func _enforce_map_bounds() -> void:
	var lim := _arena_limit()
	var oob := absf(global_position.x) > lim or absf(global_position.z) > lim
	if not oob:
		return
	global_position.x = clampf(global_position.x, -lim, lim)
	global_position.z = clampf(global_position.z, -lim, lim)
	var inward := Vector3(-global_position.x, 0.0, -global_position.z)
	if inward.length_squared() > 0.001:
		inward = inward.normalized()
		rotation.y = lerp_angle(rotation.y, atan2(-inward.x, -inward.z), 0.35)
	if _waypoints.size() > 1:
		_wp_index = (_wp_index + 1) % _waypoints.size()


func _frontline_map() -> String:
	var scene := _find_level_scene()
	if scene == null:
		return ""
	return String(scene.get("frontline_map")) if scene.get("frontline_map") != null else ""


## On the procedural frontline maps the analytic terrain is authoritative.
## A downward physics ray can hit a warehouse roof or a bridge deck, which is
## exactly how vehicles ended up driving on rooftops.  Use the height field for
## ground units; only fall back to raycasts on the legacy GLB maps.
func _terrain_ground(x: float, z: float) -> Dictionary:
	var map := _frontline_map()
	if map == "airport" or map == "lis_forest_freestyle" or map == "ruins":
		# Airport and the forest use authored GLB terrain; the analytic
		# height field returns 0 and would make vehicles float over the river.
		# The level owns a physics raycast ground probe for both.
		# The airport GLB merges every material into a few huge concave
		# colliders.  A downward ray therefore alternates between tarmac,
		# paint, wreckage and roof faces as the vehicle drives, which made
		# every unit bob up and down like a pogo stick.  The map already has a
		# single authoritative apron height — use it instead of raycasts.
		var level := _find_level_scene()
		var gy := 0.12
		if level != null and level.has_method("_find_ground_y"):
			gy = float(level.call("_find_ground_y", x, z))
		return {"y": gy, "normal": Vector3.UP}
	if map.is_empty():
		return {}
	if map == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var on_canal_bridge := (absf(x + 110.0) < 10.5 or absf(x - 110.0) < 10.5) \
				and absf(z - canal_z) < 25.0
		if on_canal_bridge:
			return {"y": 1.15, "normal": Vector3.UP}
	var y := TerrainQueryScript.height_at(map, x, z)
	var dx := TerrainQueryScript.height_at(map, x + 1.5, z) \
			- TerrainQueryScript.height_at(map, x - 1.5, z)
	var dz := TerrainQueryScript.height_at(map, x, z + 1.5) \
			- TerrainQueryScript.height_at(map, x, z - 1.5)
	var n := Vector3(-dx, 3.0, -dz).normalized()
	return {"y": y, "normal": n}


func _sample_ground(x: float, z: float) -> Dictionary:
	var terrain := _terrain_ground(x, z)
	if not terrain.is_empty():
		return terrain
	var world := get_world_3d()
	if world == null:
		return {"y": _ground, "normal": Vector3.UP}
	var space := world.direct_space_state
	if space == null:
		return {"y": _ground, "normal": Vector3.UP}
	var now := Time.get_ticks_msec()
	if now - _sample_excl_at_ms >= 250 or _sample_excl.is_empty():
		_sample_excl_at_ms = now
		_sample_excl.clear()
		_sample_excl.append(get_rid())
		if _drone is CollisionObject3D:
			_sample_excl.append((_drone as CollisionObject3D).get_rid())
		for node in _cached_group("combat_target"):
			if is_instance_valid(node) and node is CollisionObject3D:
				_sample_excl.append((node as CollisionObject3D).get_rid())
		for node in _cached_group("vehicle"):
			if is_instance_valid(node) and node is CollisionObject3D:
				_sample_excl.append((node as CollisionObject3D).get_rid())
	_ground_sample_q.from = Vector3(x, 260.0, z)
	_ground_sample_q.to = Vector3(x, -120.0, z)
	_ground_sample_q.collision_mask = 1
	_ground_sample_q.exclude = _sample_excl
	var hit := space.intersect_ray(_ground_sample_q)
	if hit.is_empty():
		return {"y": _ground, "normal": Vector3.UP}
	var pos: Vector3 = hit["position"]
	var n: Vector3 = hit.get("normal", Vector3.UP)
	if n.y < 0.35:
		n = Vector3.UP
	return {"y": pos.y, "normal": n.normalized()}


func _ground_y(x: float, z: float) -> float:
	return float(_sample_ground(x, z)["y"])


# ------------------------------------------------------------------ damage
func _armor_mitigation(hit_position: Vector3, weak_mult: float) -> float:
	if hit_position == Vector3.ZERO or weak_mult > 1.05:
		return 1.0
	if kind != Kind.TANK and kind != Kind.BMP and kind != Kind.APC:
		return 1.0
	var loc := to_local(hit_position)
	var heavy := (kind == Kind.TANK)
	# Outer blast splash beyond the hull is attenuated by spaced armor & distance,
	# while direct hits inside the hull perimeter deal full unmitigated damage.
	if loc.length() > 4.6:
		return 0.42 if heavy else 0.62
	return 1.0


func take_damage(amount: float, hit_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or not is_finite(amount):
		return
	if is_destroyed or not is_inside_tree() or not is_instance_valid(self):
		return
	var parent := get_parent()
	var valid_parent := parent != null and is_instance_valid(parent) and parent.is_inside_tree()
	var multiplier := _weak_spot_multiplier(hit_position)
	var armor_scale := _armor_mitigation(hit_position, multiplier)
	var applied := amount * multiplier * armor_scale
	var bda: Dictionary = {}
	if _armor_hitbox != null and hit_position != Vector3.ZERO:
		var raw_loc := to_local(hit_position)
		# Normalize out node scale if vehicle was uniformly scaled in _ready
		var bda_eval: Dictionary = _armor_hitbox.evaluate_hit(raw_loc, amount, raw_loc.y >= _armor_hitbox.hull_box.y * 0.85)
		bda = bda_eval
		# Blend modular ArmorHitbox evaluation cleanly (preserves strong weak-spot/cage mechanics)
		applied = float(bda_eval.get("applied_damage", applied))
		multiplier = maxf(multiplier, float(bda_eval.get("multiplier", 1.0)))
		var b_pts := int(bda_eval.get("bonus_points", 0))
		if b_pts > 0:
			_bonus_points += b_pts
		var sub_eff := str(bda_eval.get("subsystem_effect", ""))
		if sub_eff == "MOBILITY_KILL" and hostile and not bool(get_meta("mobility_killed", false)):
			_damage_speed_mult = 0.0
			set_meta("mobility_killed", true)
			var lvl_mk := _find_level_scene()
			if lvl_mk != null and is_instance_valid(lvl_mk) and lvl_mk.has_method("_on_vehicle_mobility_kill"):
				lvl_mk.call("_on_vehicle_mobility_kill", self)
		elif sub_eff == "AMMO_COOKOFF":
			set_meta("ammo_cookoff_hit", true)
			if valid_parent:
				ExplosionScript.spark_burst(parent, hit_position)
		elif sub_eff == "OPTICS_DESTROYED":
			_radar_spin = 0.0
			set_meta("optics_destroyed", true)
		elif sub_eff == "CAGE_BREACHED":
			set_meta("cope_cage_breached", true)
		var dir_bda := BattlefieldDirectorScript.find_in_tree(self)
		if dir_bda != null:
			dir_bda.report_bda(self, bda)
	health = maxf(0.0, health - applied)
	if health > 0.0 and hostile and _smoke_charges > 0 and _smoke_cd <= 0.0:
		try_deploy_smoke_screen()
	var hp_ratio := health / maxf(max_health, 1.0)
	if hp_ratio < 0.68 and hp_ratio > 0.0 and not _smoke_started:
		_smoke_started = true
		if hostile and kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM]:
			_damage_speed_mult = 0.0
			set_meta("mobility_killed", true)
			var lvl := _find_level_scene()
			if lvl != null and is_instance_valid(lvl) and lvl.has_method("_on_vehicle_mobility_kill"):
				lvl.call("_on_vehicle_mobility_kill", self)
		else:
			_damage_speed_mult = 0.72
		if valid_parent and not _visuals:
			ExplosionScript.smoke_column(parent, global_position + Vector3.UP * 1.4, 14.0)
	if hp_ratio < 0.30 and hp_ratio > 0.0 and not _fire_started:
		_fire_started = true
		if not bool(get_meta("mobility_killed", false)):
			_damage_speed_mult = 0.45
		if valid_parent and not _visuals:
			ExplosionScript.fire_column(parent, global_position + Vector3.UP * 1.1, 8.0)
	if _visuals and health > 0.0 and valid_parent:
		var point := hit_position if hit_position != Vector3.ZERO else global_position + Vector3.UP
		FieldEffect.spawn(parent, point, FieldEffect.Mode.HIT)
		if not is_instance_valid(_damage_fx):
			_damage_fx = FieldEffect.spawn(self, global_position + Vector3.UP * _muzzle_height,
					FieldEffect.Mode.DAMAGE)
		_flash()
	if hit_position != Vector3.ZERO and health > 0.0 and valid_parent:
		if not _visuals:
			ExplosionScript.spark_burst(parent, hit_position)
			DestructionFxScript.hit(parent, self, hit_position, _fx_kind(),
					clampf(applied / 70.0, 0.28, 1.0))
		CombatSfxScript.play_target_hit(parent, hit_position, false,
				kind in [Kind.TANK, Kind.BMP, Kind.APC, Kind.SAM])
	if health <= 0.0:
		if multiplier >= 1.22:
			set_meta("critical_weak_spot_kill", true)
			points += 200
		_destroy()


func _spawn_hit_fx(hit_position: Vector3, power: float = 1.0) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hit_fx_ms < 110:
		return
	_last_hit_fx_ms = now
	var pos := hit_position if hit_position != Vector3.ZERO \
			else global_position + Vector3.UP * _muzzle_height * 0.6
	DestructionFxScript.hit(get_parent(), self, pos, _fx_kind(), power)


func _fx_kind() -> String:
	match kind:
		Kind.TANK:
			return "tank"
		Kind.BMP:
			return "bmp"
		Kind.APC:
			return "apc"
		Kind.TRUCK:
			return "truck"
		Kind.SAM:
			return "sam"
		Kind.HELI:
			return "heli"
		Kind.SHAHED:
			return "shahed"
	return "vehicle"


func _flash() -> void:
	if _flash_mesh.is_empty():
		return
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.albedo_color = Color(1.0, 0.7, 0.3, 0.6)
	_flash_token += 1
	var token := _flash_token
	for mesh in _flash_mesh:
		if is_instance_valid(mesh):
			mesh.material_overlay = _flash_material
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	await tree.create_timer(0.08).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	if is_destroyed:
		# The killing hit landed inside the 80 ms flash window.  The old code
		# returned here and left the additive overlay on the wreck forever,
		# which is why burned-out vehicles glowed pink/yellow.
		_clear_flash_overlay()
		return
	if token != _flash_token:
		return
	for mesh in _flash_mesh:
		if is_instance_valid(mesh):
			mesh.material_overlay = null


func _clear_flash_overlay() -> void:
	_flash_token += 1
	for mesh in _all_meshes():
		if is_instance_valid(mesh):
			mesh.material_overlay = null


func _all_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			out.append(mi)
	return out


func _destroy() -> void:
	if is_destroyed or not is_instance_valid(self):
		return
	is_destroyed = true
	_unregister_mobile_ew()
	remove_from_group("mobile_ew_vehicle")
	if _front:
		_front.set_deferred(&"monitoring", false)
	if is_instance_valid(_damage_fx):
		_damage_fx.queue_free()
	_apply_visual_lod(0)
	if _dust != null and is_instance_valid(_dust):
		_dust.emitting = false
	remove_from_group("combat_target")
	remove_from_group("primary_combat_target")
	remove_from_group("bonus_combat_target")
	remove_from_group("air_target")
	collision_layer = 0
	collision_mask = 0
	_clear_flash_overlay()
	if _engine_player != null and is_instance_valid(_engine_player):
		_engine_player.stop()
	if _track_player != null and is_instance_valid(_track_player):
		_track_player.stop()
	if _wheel_player != null and is_instance_valid(_wheel_player):
		_wheel_player.stop()
	var parent := get_parent()
	var aerial := kind == Kind.HELI or kind == Kind.SHAHED
	var gy := _ground_y(global_position.x, global_position.z)
	if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
		# Approved DestructionFx look.  The live Vehicle keeps its own char
		# timing and its physics crash fall, so the presentation layer only
		# supplies the blast, debris and fire.
		if _visuals:
			var pos := global_position + Vector3.UP * (0.9 if aerial else 1.65)
			if DisplayServer.get_name() != "headless":
				DestructionFxScript.spawn_multiphase_explosion(parent, pos, 0.65 if aerial else 1.35, gy, aerial)
			if not aerial:
				FieldEffect.spawn(parent, pos + global_basis * Vector3(0, 0.65, 0.96), FieldEffect.Mode.WRECK, 1.55)
		else:
			DestructionFxScript.destroy(parent, self, _fx_kind(), gy, {
				"char_unit": false,
				"move_unit": false,
				"burn": not aerial,
				"debris": true,
			})
		CombatSfxScript.play_boom(parent, global_position, 4.5, true, true)
		_route_last_sfx_bus(parent, &"Combat")
		if not aerial:
			CombatSfxScript.start_burning(parent, global_position, 28.0)
			_route_last_sfx_bus(parent, &"Combat")
			# Secondary ammo crackle shortly after the main blast. Guarded so a
			# destroyed vehicle freed before the timer fires stays silent.
			var cookoff_tree := get_tree()
			if kind != Kind.TRUCK and cookoff_tree != null:
				var cookoff_at := global_position
				var cookoff_parent := parent
				var cookoff_parent_id := cookoff_parent.get_instance_id() if cookoff_parent != null else 0
				var cookoff_self_id := get_instance_id()
				cookoff_tree.create_timer(0.35).timeout.connect(func():
					var veh := instance_from_id(cookoff_self_id)
					var par := instance_from_id(cookoff_parent_id) as Node
					if veh != null and par != null and par.is_inside_tree():
						CombatSfxScript.play_cookoff(par, cookoff_at, -6.0))

	if aerial:
		if kind == Kind.HELI and parent != null:
			CombatSfxScript.play_heli_fall(parent, global_position, -1.5)
		_start_crash_fall(gy)
	else:
		_char_hull()
		_settle_wreck(gy)
		if _visuals:
			set_physics_process(false)
		elif QualityManager.get_active_level() != QualityManager.Level.LOW:
			_spawn_cookoff_smoke()

	destroyed.emit(points + _bonus_points)


## Burn the hull to a dark, rough wreck (darkening albedo + raising roughness).
func _char_hull() -> void:
	var scorch_mat := StandardMaterial3D.new()
	scorch_mat.albedo_color = Color(0.11, 0.10, 0.095)
	scorch_mat.roughness = 0.97
	scorch_mat.metallic = 0.08
	# Char every mesh, preserving textured detail darkened when possible.
	for mesh in _all_meshes():
		if not is_instance_valid(mesh) or mesh.mesh == null or mesh.name == &"HullShadow":
			continue
		mesh.material_overlay = null
		var surf_count := mesh.mesh.get_surface_count()
		var has_surface_shader := false
		for s in range(surf_count):
			var mat := mesh.get_active_material(s)
			if mat is ShaderMaterial and mat.shader == FieldVisuals.SURFACE:
				has_surface_shader = true
				break
		if has_surface_shader:
			mesh.set_instance_shader_parameter(&"scorch", 1.0)
			for s in range(surf_count):
				var mat := mesh.get_active_material(s)
				if mat is StandardMaterial3D:
					var charred_s := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					charred_s.albedo_color = charred_s.albedo_color * Color(0.16, 0.145, 0.135, 1.0)
					charred_s.roughness = clampf(maxf(charred_s.roughness, 0.94), 0.0, 1.0)
					charred_s.metallic = clampf(minf(charred_s.metallic, 0.15), 0.0, 1.0)
					charred_s.emission_enabled = false
					mesh.set_surface_override_material(s, charred_s)
		else:
			var active_mat := mesh.get_active_material(0)
			if active_mat is StandardMaterial3D:
				var charred := (active_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				charred.albedo_color = charred.albedo_color * Color(0.16, 0.145, 0.135, 1.0)
				charred.roughness = clampf(maxf(charred.roughness, 0.94), 0.0, 1.0)
				charred.metallic = clampf(minf(charred.metallic, 0.15), 0.0, 1.0)
				charred.emission_enabled = false
				mesh.material_override = charred
			else:
				mesh.material_override = scorch_mat


## Ground vehicles collapse onto their suspension, blow turret/wheels away, and smolder.
func _settle_wreck(ground: float) -> void:
	_detach_wreck_parts(ground)
	var tween := create_tween()
	tween.set_parallel(true)
	if _visuals:
		tween.tween_property(self, "position:y", position.y - 0.22, 0.48)
		tween.tween_property(self, "rotation:x", rotation.x + 0.035, 0.55)
		tween.tween_property(self, "rotation:z", rotation.z - 0.074, 0.55)
		tween.tween_property(self, "scale:y", _base_scale.y * 0.89, 0.52)
		return
	tween.tween_property(self, "position:y", position.y - 0.38, 0.55)
	tween.tween_property(self, "rotation:x", deg_to_rad(12.0), 0.55)
	tween.tween_property(self, "rotation:z", deg_to_rad(-8.5), 0.55)
	tween.tween_property(self, "scale", Vector3(_base_scale.x * 1.02, _base_scale.y * 0.82, _base_scale.z * 1.02), 0.55)


func _detach_wreck_parts(ground: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(_vehicle_model):
		VehicleWreck.break_apart(self, _vehicle_model, ground)
	if is_instance_valid(_barrel) and kind in [Kind.TANK, Kind.BMP, Kind.APC]:
		var center := _barrel.to_local(_muzzle_world()) * 0.5
		DestructionFxScript.detach(self, _barrel, ground, Vector3(6, 8, -3), 0.35, center)
	else:
		DestructionFxScript.detach(self, _turret, ground, Vector3(6, 10, -3), 0.65)
	if variant in ["ew_truck", "spaag"]:
		DestructionFxScript.detach(self, _radar, ground, Vector3(-6, 9, 3), 0.8)
	_turret = null
	if is_instance_valid(_vehicle_model):
		var cage := _vehicle_model.find_child("CopeCage", true, false) as Node3D
		DestructionFxScript.detach(self, cage, ground, Vector3(-7, 8, 3), 0.8)
		for panel in _vehicle_model.find_children("GradPack_*", "MeshInstance3D", true, false):
			var side := 1.0 if panel.get_index() % 2 == 0 else -1.0
			DestructionFxScript.detach(self, panel, ground, Vector3(side * randf_range(3.0, 7.0),
					randf_range(6.0, 10.0), randf_range(-5.0, 5.0)), 0.65)
	for i in mini(2, _wheels.size()):
		DestructionFxScript.detach(self, _wheels[i], ground,
				Vector3(-7 if i == 0 else 7, 6, randf_range(-4, 4)), _wheel_radius * 0.75)
	for side in [-1, 1]:
		var belt := get_node_or_null("TrackBelt_L" if side < 0 else "TrackBelt_R") as Node3D
		DestructionFxScript.detach(self, belt, ground, Vector3(side * 5, 6, -4), 0.25)


func _spawn_cookoff_smoke() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _cookoff_smoke != null and is_instance_valid(_cookoff_smoke):
		return
	var low := QualityManager.get_active_level() == QualityManager.Level.LOW
	var plume := GPUParticles3D.new()
	plume.name = "CookoffSmokePlume"
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.position = Vector3(0.0, 1.1, 0.0)
	plume.emitting = true
	plume.amount = 10 if low else 16
	plume.lifetime = 4.2
	plume.visibility_aabb = AABB(Vector3(-24, -1, -24), Vector3(48, 24, 48))
	var wind := DestructionFxScript._scene_wind(self)
	var wind_spd := wind.length()
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pmat.emission_sphere_radius = 0.75
	pmat.direction = (Vector3(0.0, 1.0, 0.0) + wind * 0.14).normalized()
	pmat.spread = 18.0
	pmat.initial_velocity_min = 2.4 + wind_spd * 0.15
	pmat.initial_velocity_max = 4.5 + wind_spd * 0.30
	pmat.gravity = Vector3(0.0, 0.45, 0.0) + wind * 0.42
	pmat.damping_min = 0.4
	pmat.damping_max = 0.8
	pmat.scale_min = 1.6
	pmat.scale_max = 3.6
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([
		Color(0.14, 0.13, 0.13, 0.0),
		Color(0.18, 0.17, 0.17, 0.44),
		Color(0.24, 0.24, 0.24, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pmat.color_ramp = ramp
	pmat.scale_curve = preload("res://scripts/util/particle_profiles.gd").expansion()
	plume.process_material = pmat
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 1.4)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = DestructionFxScript.create_cloud_puff_texture()
	quad.material = mat
	plume.draw_pass_1 = quad
	add_child(plume)
	_cookoff_smoke = plume


func _start_crash_fall(ground_y: float = 1.0e20) -> void:
	_crash_falling = true
	_fall_time = 0.0
	var fwd := -global_transform.basis.z
	var carry := fwd * (_engine_speed * 0.35)
	_crash_vel = Vector3(carry.x, -3.0, carry.z)
	# Sample the ground once, before the new debris pieces exist.  A per-frame
	# raycast would hit our own falling debris and "land" the wreck in mid-air.
	_crash_ground_y = ground_y if ground_y < 1.0e19 \
			else _ground_y(global_position.x, global_position.z)
	_crash_spin = randf_range(-2.4, 2.4)
	_crash_roll = randf_range(-1.4, 1.4)
	_crash_pitch = deg_to_rad(randf_range(24.0, 55.0))
	_crash_trail_cd = 0.0
	# Approved fire/smoke trail follows the falling wreck.
	if _visuals:
		_crash_vel = _flight_velocity * 0.83
		_crash_vel.y = minf(_crash_vel.y, -1.8)
		_crash_spin = (1.0 if _crash_spin >= 0.0 else -1.0) * maxf(absf(_crash_spin), 0.85)
		_crash_roll = clampf(_crash_roll, -0.8, 0.8)
		_sweep = FieldVisuals.sweep(self)
		var level := _find_level_scene()
		var pilot := level.get_node_or_null("Drone") as CollisionObject3D if level else null
		if pilot != null:
			_sweep.add_exception(pilot)
		_trail_fx = FieldEffect.spawn(self, global_position + Vector3.UP, FieldEffect.Mode.TRAIL)
	else:
		DestructionFxScript.trail(self)
	if _rotor != null:
		_rotor.rotation.y += randf_range(0.0, TAU)


func _update_crash_fall(delta: float) -> void:
	if not _crash_falling:
		return
	if kind == Kind.HELI:
		var rotor_dt := _visuals.tick(delta) * exp(-0.56 * _fall_time) if _visuals else delta
		if _rotor != null:
			_rotor.rotation.y += rotor_dt * 14.0
		if _tail_rotor != null:
			_tail_rotor.rotation.x += rotor_dt * 20.0
	if _visuals:
		_fall_time += delta
		_crash_vel.y -= 9.81 * delta
		_crash_vel.x *= exp(-0.22 * delta)
		_crash_vel.z *= exp(-0.22 * delta)
		var drift := _crash_vel * delta
		rotation.y += _crash_spin * delta * smoothstep(0.0, 0.9, _fall_time)
		rotation.z = lerp_angle(rotation.z, _crash_roll + 0.32 * sin(_fall_time * 3.2), delta * 1.6)
		rotation.x = lerp_angle(rotation.x, -_crash_pitch, delta * 1.15)
		if FieldVisuals.contact(_sweep, global_position, drift, 0.48):
			global_position = _sweep.get_collision_point()
			_crash_impact(global_position.y)
		elif global_position.y + drift.y <= _crash_ground_y or _fall_time > 12.0:
			_crash_impact(_crash_ground_y)
		else:
			global_position += drift
		return
	_crash_vel.y -= 21.0 * delta
	_crash_vel.x *= 1.0 - delta * 0.35
	_crash_vel.z *= 1.0 - delta * 0.35
	global_position += _crash_vel * delta
	rotation.y += _crash_spin * delta
	rotation.z += _crash_roll * delta
	rotation.x = lerp_angle(rotation.x, _crash_pitch, clampf(delta * 1.4, 0.0, 1.0))
	var t_ground := _terrain_ground(global_position.x, global_position.z)
	var gy := float(t_ground["y"]) if not t_ground.is_empty() else _crash_ground_y
	if global_position.y <= gy + 0.55:
		_crash_impact(gy)


func _crash_impact(gy: float) -> void:
	_crash_falling = false
	DestructionFxScript.detach(self, _rotor, gy, Vector3(-5, 8, 2), 0.55)
	DestructionFxScript.detach(self, _tail_rotor, gy, Vector3(6, 6, -4))
	if is_instance_valid(_vehicle_model):
		VehicleWreck.break_apart(self, _vehicle_model, gy)
	_crash_vel = Vector3.ZERO
	global_position.y = gy + 0.18
	rotation.x = deg_to_rad(14.0)
	rotation.z += randf_range(-0.28, 0.28)
	scale = Vector3(_base_scale.x * 1.05, _base_scale.y * 0.72, _base_scale.z * 1.05)
	if kind == Kind.HELI and is_instance_valid(_vehicle_model):
		# The imported fuselage rests on local Y=0. Keeping its airborne
		# bank and pitch here buries the nose and blades below the terrain.
		rotation.x = deg_to_rad(3.0)
		rotation.z = clampf(wrapf(rotation.z, -PI, PI), -0.18, 0.18)
	var parent := get_parent()
	if _visuals:
		set_physics_process(false)
		if is_instance_valid(_trail_fx):
			_trail_fx.queue_free()
		_char_hull()
	else:
		DestructionFxScript.stop_trail(self)
	if parent != null:
		if _visuals:
			var size := 1.65 if kind == Kind.HELI else 0.9
			var pos := global_position + Vector3.UP * size
			if DisplayServer.get_name() != "headless":
				DestructionFxScript.spawn_multiphase_explosion(parent, pos, size, gy)
			FieldEffect.spawn(parent, pos, FieldEffect.Mode.WRECK, size)
		else:
			DestructionFxScript.impact(parent, self, _fx_kind(), gy)
		CombatSfxScript.play_boom(parent, global_position, 4.5, true, true)
		_route_last_sfx_bus(parent, &"Combat")
		CombatSfxScript.start_burning(parent, global_position, 30.0)
		_route_last_sfx_bus(parent, &"Combat")
	if not _visuals and QualityManager.get_active_level() != QualityManager.Level.LOW:
		_spawn_cookoff_smoke()


func _spawn_debris(parent: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.15, 0.13, 0.12)
	debris_mat.roughness = 0.95
	var count := 5
	for i in range(count):
		var piece := RigidBody3D.new()
		piece.mass = 4.0
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := Vector3(randf_range(0.2, 0.5), randf_range(0.15, 0.3), randf_range(0.3, 0.7))
		bm.size = s
		mi.mesh = bm
		mi.material_override = debris_mat
		piece.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s
		cs.shape = bs
		piece.add_child(cs)
		parent.add_child(piece)
		piece.global_position = global_position + Vector3(randf_range(-1.2, 1.2), 1.2, randf_range(-1.2, 1.2))
		var impulse := Vector3(randf_range(-6.0, 6.0), randf_range(6.0, 14.0), randf_range(-6.0, 6.0))
		piece.apply_central_impulse(impulse * piece.mass)
		piece.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = 6.0
		piece.add_child(timer)
		timer.timeout.connect(piece.queue_free)
		timer.start()
