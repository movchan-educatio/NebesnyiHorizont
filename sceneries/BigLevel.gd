## Big procedural maps level.
##
## Loads one of three large maps based on the menu mode and runs the
## full mission loop for it:
##   TUTORIAL - 10-module flight school course
##   TRAINING - fly through 24 rings (or free-flight with Ghost)
##   COMBAT   - the combat layer (targets / AA / infantry) plus moving armour
##
## Also spawns moving vehicles, upgrades the environment (fog, glow, SSAO,
## ACES tonemap) and shows a start banner / results screen.
extends "res://sceneries/Level.gd"
const FreestylePropsScript := preload("res://scripts/util/freestyle_course_props.gd")
const WinterSnowScript := preload("res://scripts/util/winter_snow_system.gd")

const VEHICLE := preload("res://combat/vehicle.gd")
const DESTRUCTIBLE := preload("res://combat/destructible_building.gd")
const PayloadScript = preload("res://combat/payload.gd")
const BombBallisticsScript = preload("res://combat/ballistics.gd")
const EnemyRiflemanScript = preload("res://combat/enemy_infantry.gd")
const AAGunScript = preload("res://combat/aa_gun.gd")
const KamikazeDroneScript = preload("res://combat/enemy_kamikaze_drone.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const DestructionFxScript = preload("res://combat/destruction_fx.gd")
const StickOverlayScript = preload("res://HUD/StickOverlay.gd")
const AmbientBattleScript = preload("res://combat/ambient_battle.gd")
const FoliageSystemScript = preload("res://scripts/util/foliage_system.gd")
const FrontlineTerrainScript = preload("res://scripts/util/frontline_terrain.gd")
const ValleySceneBuilderScript = preload("res://scripts/util/valley_scene_builder.gd")
const QualityManagerScript = preload("res://scripts/util/quality_manager.gd")
const MaterialUpgraderScript = preload("res://scripts/util/material_upgrader.gd")
const FlightSchool = preload("res://scripts/util/flight_school.gd")
const CombatTrainingScript = preload("res://scripts/util/combat_training.gd")
const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")
const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")
const LocScript = preload("res://scripts/util/localization_manager.gd")
const FpvIconsScript = preload("res://scripts/util/fpv_icons.gd")
const DronePropellerSystemScript = preload("res://scripts/util/DronePropellerSystem.gd")
const ReconKillCamScript = preload("res://scripts/combat/recon_kill_cam.gd")
const GhostScript = preload("res://drone/Ghost.gd")
const FreestyleCourseScript = preload("res://scripts/util/freestyle_course.gd")
const CourseRouteGuideScript = preload("res://scripts/util/course_route_guide.gd")
const MissionDroneSwitcherScript = preload("res://scripts/util/mission_drone_switcher.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const RainLensOverlayScript = preload("res://scripts/util/rain_lens_overlay.gd")
const DroneWeaponControllerScript = preload("res://combat/drone_weapon_controller.gd")
const LivingWorldScript = preload("res://scripts/util/living_world.gd")
const OperatorLaunchControllerScript := preload("res://scripts/util/operator_launch_controller.gd")
const FixedWingCatapultScript := preload("res://scripts/util/fixed_wing_catapult.gd")
const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")
const WindFieldSystemScript := preload("res://scripts/level/wind_field_system.gd")
const BattlefieldDirectorScript := preload("res://combat/battlefield_director.gd")
const FriendlyRelayDroneScript := preload("res://combat/relay_drone.gd")
const DayNightCycleScript := preload("res://scripts/level/day_night_cycle.gd")
const ThermalVisionSystemScript := preload("res://scripts/level/thermal_vision_system.gd")
const ReconStrikeChainScript := preload("res://combat/recon_strike_chain.gd")
const ArmorHitboxScript := preload("res://combat/armor_hitbox.gd")
const CareerProgressionScript := preload("res://scripts/career/career_progression.gd")
const ContractManagerScript := preload("res://scripts/career/contract_manager.gd")
const MultiplayerBridgeScript := preload("res://scripts/util/multiplayer_session_bridge.gd")
const GhostRacingManagerScript := preload("res://scripts/replay/ghost_racing_manager.gd")
const MAIN_MENU := "res://GUI/MainMenu.tscn"
const MOBILE_MENU := "res://GUI/mobile/MobileMenu.tscn"

## Змінні (не const), щоб великі карти (наприклад аеропорт) могли збільшити
## безпечну зону, не змінюючи логіку базового рівня.
## Authored maps (oil rig / forest) ship their own materials/shaders; the
## legacy material upgrader would replace the ocean shader with flat white PBR.
var skip_material_upgrade := false
var MAP_FLIGHT_BOUND := 182.0
var MAP_GROUND_SAFE := 152.0
var MAP_AIR_SAFE := 172.0
const MIN_ENEMY_SPAWN_DIST_GROUND := 115.0
const MIN_ENEMY_SPAWN_DIST_AIR := 130.0

## Cached per-map sky materials for the authored forest map.  The global
## QualityManager forces the warm baked panorama on every level, so the forest
## needs its own override; keep one material per resolution to avoid rebuilding
## it on every quality change.
static var _forest_sky_materials := {}


static func clear_shared_sky_cache() -> void:
	_forest_sky_materials.clear()
	_weather_dust_tex_cache = null
	_weather_rain_tex_cache = null
	_weather_dust_quad_cache = null
	_weather_rain_quad_cache = null

## Air-target engagement envelope for campaign missions 3 and 4.
## Both sorties are kinetic-intercept missions flown with a stock strike quad,
## so the targets must stay inside the altitude band the drone can climb to and
## at a speed the player can close on.  The old 30-54 m / 23-28 m/s band put the
## helicopter and Shaheds above the practical zoom envelope, which made the
## missions effectively unwinnable.
const AIR_MISSION_HELI_ALT := Vector2(20.0, 30.0)
const AIR_MISSION_HELI_SPEED := Vector2(10.5, 12.5)
const AIR_MISSION_SHAHED_ALT_1 := Vector2(18.0, 24.0)
const AIR_MISSION_SHAHED_ALT_2 := Vector2(22.0, 30.0)
const AIR_MISSION_SHAHED_SPEED := Vector2(16.0, 20.0)

## Special op 10 — cruise missile intercept.  Four waves sweep the full arena
## west -> east.  Speeds/altitudes stay inside the stock strike quad's zoom
## envelope so a mobile pilot can actually intercept them.
## One missile per wave so a mobile pilot has time to line up every shot.
const MISSILE_WAVE_COUNTS := [1, 1, 1, 1, 1, 1]
const MISSILE_FIRST_WAVE_DELAY := 14.0
const MISSILE_WAVE_INTERVAL := 30.0
const MISSILE_WARNING_LEAD := 8.0
## Base values are tuned for the 152 m frontline arenas.  A 900 m airport
## crossing must scale with the map, otherwise the missile crawls for over a
## minute and the wave cadence breaks down.
const MISSILE_SPEED := Vector2(11.0, 15.5)
const MISSILE_ALTITUDE := Vector2(20.0, 34.0)
const MISSILE_ARENA_REF := 152.0
const MISSILE_MIN_BIG_MAP_ALT := 66.0
const MISSILE_MAX_LEAKS := 5
const MISSILE_LANE_HALF := 88.0

var _map_root: Node3D = null
var _triggers: Node3D = null
var _hud: CanvasLayer = null
var _results_canvas_layer: CanvasLayer = null
var _hud_label: Label = null
var _hud_message: Label = null
var _elrs_status_label: Label = null
var _touch_controls: Node = null
var _crosshair: Control = null
var _stick_overlay: Control = null
var _diag: Label = null
var _diag_on := false
var _test_frames := -1
var _test_y0 := 0.0
var _test_max := -1e9
var _results: Control = null
var _results_panel: PanelContainer = null
var _results_kicker: Label = null
var _results_retry_btn: Button = null
var _results_stats: Label = null
var _chain_brief_layer: CanvasLayer = null
var _chain_brief: Control = null
var _chain_brief_panel: PanelContainer = null
var _chain_brief_start: Button = null
var _briefing_hid_touch := false
var _telem_left: Label = null
var _telem_right: Label = null
var _battery := 25.2
var _mah := 0.0
var _fps_ema := 120.0
var _scene_uptime := 0.0

var _rings_passed := 0
var _rings_total := 0
var _training_rings: Array[Area3D] = []
var _training_ring_positions: Array[Vector3] = []
var _freestyle_ring_specs: Array[Dictionary] = []
## Authored courses (Airport) intentionally thread real architecture: window
## breaches, hangar doors, under-overpass arches.  The generic "keep gates out
## of landmarks" heuristic would reject them, so those maps validate only that
## the trigger volume itself is reachable at drone scale.
var _freestyle_course_authored := false
var _freestyle_ghost_saved_once := false
var _training_ring_spawn_queued := false
var _route_guide: Node3D = null
var _ring_pulse := 0.0
var _nav_marker: Label = null
var _vehicles: Array[Vehicle] = []
var _infantry_units: Array[Node3D] = []
var _kills := {}
var _mission_targets_total := 0
var _mission_targets_destroyed := 0
var _sortie_airframes_total := 3
var _sortie_airframes_left := 3
var _airframe_consumed_this_life := false
var _low_bonus_infantry_count := 0
var _aa_guns: Array[Node3D] = []
## Random per-load offset applied to the authored combat target positions, so
## infantry/armour never spawn in the exact same spot twice.
var _mission_offset := Vector3.ZERO
var _offset_targets := false
var _results_title: Label = null
var _next_mission_btn: Button = null

var _mission_started := false
var _mission_phase := 0
var _mission_phase_hold := 0.0
var _mission_phase_active := false
var _recon_point := Vector3.ZERO
var _extract_point := Vector3.ZERO
var _mission_finished := false
var _mission_failed := false
var _mission_time := 0.0
var _score := 0
var _ground_y := 0.0
var _ground_guard_timer := 0.0
var _hud_tick := 0.0
var _telemetry_tick := 0.0
var _telemetry_accum := 0.0
var _nav_tick := 0.0
var _osd_visible := true
var _fpv_rig: Node3D = null
var _reb: RebSystem = null
## Empty = the original valley maps.  Set by the frontline scenes
## (steppe / village / industrial / wetlands) to build the new terrain.
@export var frontline_map := ""
var _fpv_payload: Node3D = null
var _payload_rest := Transform3D.IDENTITY
var _payload_dropped := false
var _payload_enabled := false
var _payload_ammo_left := 0
var _heavy_bomber := false
var _bomb_nodes: Array[Node3D] = []
var _living_world: Node3D = null
var _kill_streak: int = 0
var _kill_streak_timer: float = 0.0
var _bomb_sight: BombSight = null
var _bomb_cooldown := 0.0
## Horizon-stabilised belly camera for bomber/dropper missions.  It is a level
## child, not an airframe child, so pitch/roll oscillation never tilts the sight.
var _bomb_drop_cam: Camera3D = null
var _bomb_cam_active := false
var _bomb_cam_zoom := 1
## Polled edges make payload switches work even when a radio maps an AUX
## toggle to a raw Joypad Axis instead of a Button/synthetic action.
var _payload_axis_drop_prev := false
var _payload_axis_trigger_prev := false
var _payload_axis_poll_ready := false
var _bomb_release_arm: Node3D = null
var _bomb_kind := "82mm"
var _model_root: Node3D = null
var _wind_player: AudioStreamPlayer = null
var _ambient_env_player: AudioStreamPlayer = null
var _rain_ambient_player: AudioStreamPlayer = null
var _beeper_player: AudioStreamPlayer = null
var _alert_player: AudioStreamPlayer = null
var _ew_crackle_player: AudioStreamPlayer = null
var _beeper_timer := 0.0
var _wind_indicator: Label = null
var _jamming_announced := false
var _low_battery_announced := false
var _radio_subtitle: Label = null
var _radio_subtitle_timer := 0.0
var _radio_cooldown := 0.0
var _audio_duck_timer := 0.0
var _ew_was_active := false
var _lq_was_critical := false
var _lq_warn_timer := 0.0
var _threat_indicator: Label = null
var _threat_position := Vector3.ZERO
var _threat_kind := ""
var _threat_timer := 0.0
var _threat_scan_tick := 0.0
var _sam_warn_timer := 0.0
var _kamikaze_warn_timer := 0.0
var _special_index := 0
var _special_hold := 0.0
var _special_zones: Array[Dictionary] = []
var _special_beacons: Array[Node3D] = []
var _special_convoy: Vehicle = null
var _special_convoy_dest := Vector3.ZERO
var _special_convoy_start := Vector3.ZERO
var _special_convoy_far_timer := 0.0
var _special_convoy_warned := false
var _special_convoy_stall_anchor := Vector3.ZERO
var _special_convoy_stall := 0.0
var _special_convoy_recoveries := 0
var _special_convoy_b: Vehicle = null
var _special_convoy_b_dest := Vector3.ZERO
var _special_convoy_b_start := Vector3.ZERO
var _special_convoy_b_stall_anchor := Vector3.ZERO
var _special_convoy_b_stall := 0.0
var _special_convoy_b_recoveries := 0
var _dawn_defense_pos := Vector3.ZERO
var _dawn_defense_beacon: Node3D = null
## Corridor kept free of procedural props/trees by the airport level.  Filled
## by the route planner when the escort mission is set up on a large map.
var _reserved_ground_route: Array[Vector3] = []
const RESERVED_ROUTE_CLEARANCE := 17.0
var _special_extract_active := false
var _special_extract_point := Vector3.ZERO
var _special_extract_hold := 0.0
var _special_extract_beacon: Node3D = null
var _special_pickup_prop: Node3D = null
## Cruise missile intercept (special op 10) runtime state.
var _intercept_wave := 0
var _intercept_timer := 0.0
var _intercept_warned := false
var _intercept_leaks := 0
var _intercept_missiles: Array[Dictionary] = []
var _intercept_warning_label: Label = null
var _combat_music: AudioStreamPlayer = null
var _combat_music_target_db := -26.0
var _audio_mix_tick := 0.0
var _rig_visible := true
var _weather := 0
## Mobile-safe rain-on-lens layer (8).  Hidden and unprocessed outside Rain/Storm.
var _rain_lens_overlay: CanvasLayer = null
enum VisionMode { NORMAL = 0, NVG = 1, FLIR_WHITE_HOT = 2, FLIR_BLACK_HOT = 3 }
var _vision_mode: VisionMode = VisionMode.NORMAL
var _vision_overlay: ColorRect = null
var _vision_material: ShaderMaterial = null
var _battlefield_director: BattlefieldDirectorScript = null
var _relay_drone: FriendlyRelayDroneScript = null
var _day_night_cycle: DayNightCycleScript = null
var _thermal_vision: ThermalVisionSystemScript = null
var _recon_strike_chain: ReconStrikeChainScript = null
var _thunder_timer: float = 14.0
var _lightning_light: DirectionalLight3D = null
var _lightning_flash_timer: float = 0.0
var _sun_light_energy_default: float = 1.0
var _sun_light_color_default: Color = Color(1.0, 0.96, 0.89)
var _horizon_haze_default: Color = Color(0.68, 0.72, 0.72, 1.0)
var _weather_defaults_cached := false
var _flight_school: FlightSchool = null
## Untyped on purpose: the global class cache is regenerated by the editor, so
## a preloaded script reference keeps the level runnable from a raw build.
var _combat_training = null
var _flash_token := 0
var _flash_timer: float = 0.0
## QA: survives a scene reload so the retry test can detect its second run.
static var _retry_test_round := 0
var _rain: GPUParticles3D = null
var _dust: GPUParticles3D = null
var _kill_cam: ReconKillCamScript = null
var _weapon_controller: Node = null
var _kill_cam_triggered := false
var _kill_cam_last_ms := -10000
var _pending_combat_complete := false
var _defer_loading_dismiss := false
var _pending_unmanaged_overlay_dismiss := false
var _defer_training_rings := false
var _active_dropped_payloads := 0
var _pending_post_drop_rearm := false
var _kill_cam_paused_drone := false
var _drone_switcher: Node = null
var _operator_launch: Node = null
var _catapult_launch: Node = null
var _freestyle_landmark_aabbs: Array[AABB] = []
var _pending_airframe_fail := false
var _victory_scheduled := false
var _pending_kamikaze_respawn := false
## Wave B3: enemy FPV interceptors arrive mid-mission, never at t = 0.
var _kamikaze_wave_triggered := false
var _kamikaze_wave_count := 0
var _kamikaze_pool: Array[Node] = []
var _airframe_fail_timer: Timer = null
var _kamikaze_respawn_timer: Timer = null
var _training_auto_restart_timer: Timer = null
signal level_load_completed

var is_level_ready: bool = false
var _load_slice_start_us: int = 0
## Loading stages run from several places (base map loader, per-map subclass,
## spawn phase, shader prewarm).  Remember the highest value so a later stage can
## never make the bar jump backwards.
var _load_progress_pct: float = 0.0
var _water_crash_timer: float = 0.0
var _victory_timer: Timer = null
var _weapon_reticle: Control = null
var _weapon_hit_timer: float = 0.0
var _weapon_hit_killed: bool = false
var _hit_status: Label
var _hit_status_timer: Timer
var _base_fpv_fov := 110.0
var _top_banner_stack: VBoxContainer = null
var _wind_row: HBoxContainer = null
var _radio_subtitle_panel: PanelContainer = null
var _hud_edit_preview: bool = false
var _hud_edit_saved_vis: Dictionary = {}
var _hud_edit_saved_texts: Dictionary = {}
var _perimeter_warn_timer := 0.0
var _radio_beat_01_sent := false
var _radio_beat_02_sent := false
var _radio_beat_03_sent := false
var _radio_beat_04_sent := false
var _radio_beat_02_fallback_timer := -1.0
var _ghost_node: Ghost = null
var _ghost_record_samples: Array = []
var _ghost_record_timer := 0.0
var _ghost_play_timer := 0.0
var _results_lb_btn: Button = null
var _elrs_status_timer := 2.5
var _elrs_status_last_text := ""
var _payload_drops := 0
const WARHEAD_DAMAGE := 1350.0
const WARHEAD_RADIUS := 10.5
var _payload_hits := 0
var _results_career_label: Label = null
var _results_career_bar: ProgressBar = null
var _fiber_spool_used_m := 0.0
const FIBER_SPOOL_LIMIT_M := 2500.0
const FIBER_CABLE_SEGMENTS := 26
const FIBER_CABLE_COLOR := Color(0.28, 0.93, 1.0, 1.0)
var _fiber_cable: MeshInstance3D = null
var _fiber_cable_mesh: ImmediateMesh = null
var _fiber_spool_marker: Node3D = null
var _fiber_core_mat: StandardMaterial3D = null
var _fiber_glow_mat: StandardMaterial3D = null
var _fiber_anchor := Vector3.ZERO
var _fiber_anchor_ready := false
var _fiber_snapped := false
var _fiber_low_warned := false
var _fiber_has_prev_tip := false
var _fiber_prev_tip := Vector3.ZERO
var _fiber_prev_speed := 0.0
var _fiber_trail_pts := PackedVector3Array()
var _fiber_rebuild_accum := 0.0
var _fiber_pts_buf := PackedVector3Array()
var _fiber_verts_buf := PackedVector3Array()
var _last_telem_left_text := ""
var _last_telem_right_text := ""
var _last_telem_left_lines := -1
var _last_telem_right_lines := -1
var _last_hud_label_lines := -1
var _hud_reflow_queued := false
var _last_telem_warn_state := -1
var _diag_accum := 0.0
var _last_diag_text := ""
var _perf_debug_panel: PanelContainer = null
var _perf_debug_label: Label = null
var _last_perf_debug_text := ""
var _last_strike_pos := Vector3.ZERO
var _crash_cam: Camera3D = null
var _crash_cam_active := false
var _crash_cam_orbit := 0.0
var _crash_cam_target_pos := Vector3.ZERO
var _crash_smoke_trail: Node3D = null
var _crash_handled_sortie := false
static var _session_prewarmed_keys: Dictionary = {}
static var _session_combat_fx_warmed := false
static var _session_combat_sfx_warmed := false
var _render_suspended_for_load := false
var _saved_sun_shadow_enabled := true
var _saved_ground_visible := true
var _sun_shadow_restored := false


func _on_map_instance_before_add(_instance: Node) -> void:
	pass


func _set_loading_render_suspended(suspended: bool) -> void:
	if suspended:
		if _render_suspended_for_load:
			return
		_render_suspended_for_load = true
		_sun_shadow_restored = false
		visible = false
		if _map_root != null and is_instance_valid(_map_root):
			_map_root.visible = false
		var gnd := get_node_or_null("Ground") as Node3D
		if gnd != null and is_instance_valid(gnd):
			_saved_ground_visible = gnd.visible
			gnd.visible = false
		var sun := get_node_or_null("Sun") as DirectionalLight3D
		if sun != null and is_instance_valid(sun):
			_saved_sun_shadow_enabled = sun.shadow_enabled
			sun.shadow_enabled = false
		var fpv := get_node_or_null("Drone/FPVCamera")
		if fpv != null and is_instance_valid(fpv) and fpv.has_method("set_loading_suspended"):
			fpv.call("set_loading_suspended", true)
	else:
		if not _render_suspended_for_load:
			return
		_render_suspended_for_load = false
		visible = true
		if _map_root != null and is_instance_valid(_map_root):
			_map_root.visible = true
		var gnd := get_node_or_null("Ground") as Node3D
		if gnd != null and is_instance_valid(gnd):
			gnd.visible = _saved_ground_visible
			var fg_mesh := gnd.get_node_or_null("MeshInstance3D") as VisualInstance3D
			if fg_mesh != null:
				fg_mesh.visible = false
		if not _sun_shadow_restored:
			var sun_r := get_node_or_null("Sun") as DirectionalLight3D
			if sun_r != null and is_instance_valid(sun_r):
				sun_r.shadow_enabled = _saved_sun_shadow_enabled and not OS.has_environment("QA_NO_SHADOW")
			_sun_shadow_restored = true
		var fpv := get_node_or_null("Drone/FPVCamera")
		if fpv != null and is_instance_valid(fpv) and fpv.has_method("set_loading_suspended"):
			fpv.call("set_loading_suspended", false)


func _is_en() -> bool:
	return LocScript.get_language() == LocScript.Language.EN or MenuUI.is_english()


func _txt(ua: String, en: String) -> String:
	return en if _is_en() else ua


func _clamp_ground_vec3(v: Vector3) -> Vector3:
	return Vector3(clampf(v.x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE), v.y,
			clampf(v.z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE))


func _clamp_air_vec3(v: Vector3) -> Vector3:
	return Vector3(clampf(v.x, -MAP_AIR_SAFE, MAP_AIR_SAFE), v.y,
			clampf(v.z, -MAP_AIR_SAFE, MAP_AIR_SAFE))


func _player_spawn_xz() -> Vector2:
	var d := get_node_or_null("Drone") as Node3D
	if d != null:
		return Vector2(d.global_position.x, d.global_position.z)
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		return Vector2(respawn.global_position.x, respawn.global_position.z)
	return Vector2.ZERO


func _is_safe_enemy_xz(p: Vector2, min_dist: float, bound: float, is_air: bool) -> bool:
	if absf(p.x) > bound or absf(p.y) > bound:
		return false
	if p.distance_to(_player_spawn_xz()) < min_dist:
		return false
	if not is_air and not frontline_map.is_empty():
		if not _is_ground_spot_clear(p.x, p.y):
			return false
	return true


## True when terrain/obstacles block the line of sight between the player spawn
## and `p`; needs the physics space, so it reports false when unavailable.
func _enemy_xz_has_cover(p: Vector2) -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var d := get_node_or_null("Drone") as Node3D
	var from := d.global_position if d != null else Vector3(0.0, 2.0, 0.0)
	var gy := _ground_y
	if not frontline_map.is_empty():
		gy = FrontlineTerrainScript.height_at(frontline_map, p.x, p.y)
	var q := PhysicsRayQueryParameters3D.create(from, Vector3(p.x, gy + 1.5, p.y))
	q.collision_mask = 1
	q.collide_with_areas = false
	if d is CollisionObject3D:
		q.exclude = [(d as CollisionObject3D).get_rid()]
	return not space.intersect_ray(q).is_empty()


## A safe spawn that is additionally hidden from the player spawn, or far
## enough away (>= 1.15x the minimum distance) not to be spotted instantly.
func _is_preferred_enemy_xz(p: Vector2, min_dist: float, bound: float, is_air: bool) -> bool:
	if not _is_safe_enemy_xz(p, min_dist, bound, is_air):
		return false
	if p.distance_to(_player_spawn_xz()) >= min_dist * 1.15:
		return true
	return not is_air and _enemy_xz_has_cover(p)


func _ensure_enemy_xz_clearance(pos: Vector2, min_dist: float, bound: float,
		is_air: bool) -> Vector2:
	var sp := _player_spawn_xz()
	var clamped := Vector2(clampf(pos.x, -bound, bound), clampf(pos.y, -bound, bound))
	if _is_safe_enemy_xz(clamped, min_dist, bound, is_air):
		return clamped
	var away := clamped - sp
	if away.length_squared() < 0.01:
		away = -sp
	if away.length_squared() < 0.01:
		away = Vector2(0.0, -1.0)
	var base_ang := atan2(away.y, away.x)
	# Pass 0 only accepts hidden/far candidates; pass 1 accepts any safe one.
	for pass_i in range(2):
		for extra in [6.0, 22.0, 44.0, 72.0, 104.0, 140.0]:
			var r: float = min_dist + float(extra)
			for step_i in range(16):
				var sign_dir := 1.0 if (step_i % 2 == 0) else -1.0
				var mag := float((step_i + 1) / 2) * (TAU / 16.0)
				var ang := base_ang + sign_dir * mag
				var cand: Vector2 = sp + Vector2(cos(ang), sin(ang)) * r
				cand.x = clampf(cand.x, -bound, bound)
				cand.y = clampf(cand.y, -bound, bound)
				var ok := _is_preferred_enemy_xz(cand, min_dist, bound, is_air) if pass_i == 0 \
						else _is_safe_enemy_xz(cand, min_dist, bound, is_air)
				if ok:
					return cand
	for gx in range(-136, 137, 24):
		for gz in range(-136, 137, 24):
			var gcand := Vector2(clampf(float(gx), -bound, bound), clampf(float(gz), -bound, bound))
			if _is_safe_enemy_xz(gcand, min_dist, bound, is_air):
				return gcand
	var opp := Vector2(
			-signf(sp.x if absf(sp.x) > 1.0 else 1.0) * minf(bound - 10.0, 95.0),
			-signf(sp.y if absf(sp.y) > 1.0 else 1.0) * minf(bound - 10.0, 95.0))
	if not is_air and not frontline_map.is_empty():
		var dry := _find_dry_spot(opp.x, opp.y)
		if _is_safe_enemy_xz(dry, min_dist, bound, false):
			return dry
	return opp


func _route_last_sfx_bus(bus_name: StringName) -> void:
	var count := get_child_count()
	if count <= 0:
		return
	var last := get_child(count - 1)
	if last is AudioStreamPlayer3D or last is AudioStreamPlayer:
		last.set("bus", bus_name)


func _get_current_map_id() -> String:
	if not frontline_map.is_empty():
		return frontline_map
	var sp := scene_file_path.to_lower()
	if sp.contains("airport"):
		return "airport"
	if sp.contains("ruins"):
		return "ruins"
	if sp.contains("oilrig"):
		return "oilrig"
	if sp.contains("lis"):
		return "lis_forest_freestyle"
	if sp.contains("promzona"):
		return "promzona_plavni"
	# Plain BigLevel.tscn is the legacy valley map (MainMenu maps "valley" here).
	return "valley"


func _exit_tree() -> void:
	if _operator_launch != null and is_instance_valid(_operator_launch) and _operator_launch.has_method("cleanup"):
		_operator_launch.call("cleanup")
	if _kill_cam != null and is_instance_valid(_kill_cam):
		_kill_cam.cancel()
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.disconnect(_on_viewport_size_changed)
	var joy_cb := Callable(self, "_on_joy_connection_changed")
	if Input.joy_connection_changed.is_connected(joy_cb):
		Input.joy_connection_changed.disconnect(joy_cb)
	if _touch_controls != null and is_instance_valid(_touch_controls):
		var mode_cb := Callable(self, "_on_touch_mode_changed")
		if _touch_controls.is_connected("mode_changed", mode_cb):
			_touch_controls.disconnect("mode_changed", mode_cb)
	if is_instance_valid(GameSettings):
		if GameSettings.hud_config_updated.is_connected(_on_weather_hud_config_updated):
			GameSettings.hud_config_updated.disconnect(_on_weather_hud_config_updated)
		if GameSettings.hud_config_updated.is_connected(_apply_stick_overlay):
			GameSettings.hud_config_updated.disconnect(_apply_stick_overlay)
		if GameSettings.hud_config_updated.is_connected(_on_hud_config_rig_updated):
			GameSettings.hud_config_updated.disconnect(_on_hud_config_rig_updated)
	if is_instance_valid(Global) \
			and Global.hud_layout_changed.is_connected(apply_hud_customization):
		Global.hud_layout_changed.disconnect(apply_hud_customization)
	var exit_vp := get_viewport()
	if exit_vp != null and exit_vp.size_changed.is_connected(apply_hud_customization):
		exit_vp.size_changed.disconnect(apply_hud_customization)
	MemoryManagerScript.on_level_exit(_get_current_map_id())
	_ghost_record_samples.clear()
	super._exit_tree()


func _enter_tree() -> void:
	visible = false
	var fg_mesh := get_node_or_null("Ground/MeshInstance3D") as VisualInstance3D
	if fg_mesh != null:
		fg_mesh.visible = false


func _ready() -> void:
	if Global.startup:
		Global.initialize()
	super._ready()

	# Freeze on entry: the spawn is resolved and the drone repositioned below,
	# so no physics step may move it before the pilot actually arms.
	var init_d := get_node_or_null("Drone") as RigidBody3D
	if init_d != null:
		init_d.freeze = true

	# A retry/reload must always start unpaused and focused. Results menus set
	# the tree paused, and a stale paused state after a reload used to swallow
	# the first Space press (so the drone would not arm).
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		DisplayServer.window_move_to_foreground()
	
	# Explicitly re-init inputs on scene entry to fix Space/Radio not arming.
	Controls.load_input_map()
	var _mp_bridge_script = load("res://scripts/util/multiplayer_session_bridge.gd")
	if _mp_bridge_script != null:
		_mp_bridge_script.call("attach_if_active", self)
	Controls.ensure_active_joypad()
	var radio := get_node_or_null("RadioController")
	if radio != null and radio.has_method("refresh_bindings"):
		radio.refresh_bindings()

	# Input/radio setup is deferred so a problem here can never abort level
	# start-up (that was leaving an empty yellow scene with nothing in it).
	call_deferred("_setup_input")

	if OS.has_environment("DRONE_WINDOW_DEMO") or OS.has_environment("DRONE_CRANE_DEMO") or OS.has_environment("DRONE_STATION_DEMO"):
		Global.play_mode = Global.PlayMode.TRAINING
		Global.special_mission = 0
	if OS.has_environment("DRONE_PRESET"):
		Global.drone_preset = int(OS.get_environment("DRONE_PRESET"))
	if OS.has_environment("DRONE_COMBAT_MISSION"):
		Global.play_mode = Global.PlayMode.COMBAT
		Global.combat_mission = clampi(int(OS.get_environment("DRONE_COMBAT_MISSION")), 1, 20)
		Global.special_mission = 0
	if OS.has_environment("DRONE_TUTORIAL"):
		Global.play_mode = Global.PlayMode.TUTORIAL
		Global.special_mission = 0
	elif OS.has_environment("DRONE_PLAY_MODE"):
		var pm := OS.get_environment("DRONE_PLAY_MODE").strip_edges().to_lower()
		if pm == "tutorial":
			Global.play_mode = Global.PlayMode.TUTORIAL
			Global.special_mission = 0
		elif pm == "combat":
			Global.play_mode = Global.PlayMode.COMBAT
			Global.special_mission = 0
		elif pm == "training":
			Global.play_mode = Global.PlayMode.TRAINING
			Global.special_mission = 0
	if OS.has_environment("DRONE_MAP"):
		frontline_map = OS.get_environment("DRONE_MAP")
	Global.combat_mission = clampi(Global.combat_mission, 1, 20)

	var intended_play_mode := Global.play_mode
	var intended_combat_mission := Global.combat_mission
	var intended_special_mission := Global.special_mission
	var intended_drone_preset := Global.drone_preset
	var intended_difficulty := Global.difficulty

	_apply_flight_hud_defaults()

	_map_root = get_node_or_null("MapRoot") as Node3D
	_triggers = get_node_or_null("Triggers") as Node3D
	_set_loading_render_suspended(true)
	var t_ready_start := Time.get_ticks_msec()
	var t_step := t_ready_start
	var map_timing_id := _get_current_map_id()
	MemoryManagerScript.set_active_map_id(map_timing_id)
	_set_load_progress(52.0,
			"ЗАВАНТАЖЕННЯ РЕЛЬЄФУ…" if not MenuUI.is_english() else "LOADING TERRAIN…")
	await _load_map_async()
	var t_map_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	# Ensure tree is unpaused before awaiting physics_frame so loading can never hang.
	get_tree().paused = false
	# Let the freshly instantiated map register its collision before probing it.
	await get_tree().physics_frame
	if _is_authored_glb_map():
		for _probe_frame in range(2):
			var w3d := get_world_3d()
			var probe_space := w3d.direct_space_state if w3d != null else null
			if probe_space != null:
				var probe := PhysicsRayQueryParameters3D.create(
						Vector3(0.0, 300.0, 0.0), Vector3(0.0, -300.0, 0.0))
				probe.collision_mask = 1
				var probe_hit := probe_space.intersect_ray(probe)
				if not probe_hit.is_empty():
					break
			await get_tree().physics_frame
	var t_probe_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()

	# PauseMenu defers MobileMenu._ready(), which reloads Menu.cfg / HUD.cfg on
	# frame 1 and can clobber env-var or menu-chosen flight mode/preset/HUD.
	Global.play_mode = intended_play_mode
	Global.combat_mission = intended_combat_mission
	Global.special_mission = intended_special_mission
	Global.drone_preset = intended_drone_preset
	Global.difficulty = intended_difficulty
	if Global.play_mode == Global.PlayMode.COMBAT or Global.combat_training:
		var cs_check := get_node_or_null("CombatSystem")
		if cs_check != null and cs_check.has_method("ensure_active"):
			cs_check.call("ensure_active")
	_apply_flight_hud_defaults()

	var d := get_node_or_null("Drone") as Drone
	if d != null:
		d._on_hud_config_updated()
		if not d.crashed.is_connected(_on_drone_crashed):
			d.crashed.connect(_on_drone_crashed)
		if d.has_signal("hard_impact") \
				and not d.hard_impact.is_connected(_on_drone_hard_impact):
			d.hard_impact.connect(_on_drone_hard_impact)
		if d.has_signal("propeller_damaged") \
				and not d.propeller_damaged.is_connected(_on_drone_propeller_damaged):
			d.propeller_damaged.connect(_on_drone_propeller_damaged)
	# Combat targets get a fresh area offset every load.  The launch point is
	# computed from the same offset so the drone always starts far away.
	if Global.play_mode == Global.PlayMode.COMBAT:
		_mission_offset = Vector3(randf_range(-28.0, 28.0), 0.0,
				randf_range(-22.0, 22.0))
	_place_drone_over_ground()
	var t_place_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	if d != null and not has_meta("disable_procedural_grass"):
		var g_cnt := int(QualityManagerScript.get_value("grass_count", 2200))
		var g_rad := float(QualityManagerScript.get_value("grass_range", 75.0))
		# NOTE: raw linear values passed as Vector3 uniforms, not sRGB colours.
		# They track the PBR ground: straw blades on the dry maps, darker reed
		# green in the marsh.
		var dry := frontline_map != "wetlands"
		var g_base := Color(0.085, 0.080, 0.035) if dry else Color(0.045, 0.070, 0.022)
		var g_tip := Color(0.240, 0.215, 0.095) if dry else Color(0.115, 0.165, 0.055)
		var g_center := Vector3(d.global_position.x, _ground_y, d.global_position.z)
		if _spawn_inside_hall:
			# The player spawns inside the hall, but the first exterior view must
			# still have the dense new grass.  Centre the carpet just outside the
			# east door instead of skipping it entirely.
			var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(
					frontline_map, {})
			if not site.is_empty():
				var c: Vector2 = site["center"]
				var half: Vector2 = site["half"]
				g_center = Vector3(c.x + half.x + 32.0, _ground_y, c.y)
				g_rad = minf(g_rad, 42.0)
		var fg_script = load("res://scripts/util/follow_grass.gd")
		if fg_script != null:
			var fg = fg_script.new()
			fg.name = "FollowGrass"
			add_child(fg)
			var grass_map := frontline_map if not frontline_map.is_empty() else "valley"
			fg.setup(grass_map, QualityManagerScript.get_active_level())
			fg.set_spawn_clear(Vector3(d.global_position.x, _ground_y,
					d.global_position.z), 9.0)
			var grass_center := Vector3(d.global_position.x, _ground_y,
					d.global_position.z)
			fg.prime(grass_center)
	var t_grass_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	_hide_drone_visuals(d)
	var preset_drone := get_node_or_null("Drone")
	if preset_drone != null:
		# Level._ready() already applies Global.drone_preset before BigLevel
		# runs.  Only re-apply when the preset or active Workshop config changed.
		var cur_model := preset_drone.get_node_or_null("DroneModel") as Node3D
		var cur_preset := int(preset_drone.get("current_preset_index")) if preset_drone.get("current_preset_index") != null else -1
		var cur_rev := int(cur_model.get_meta("workshop_config_rev", -1)) if cur_model != null else -1
		if cur_model == null or cur_preset != Global.drone_preset \
				or cur_rev != DroneCatalog.get_workshop_config_revision():
			DroneCatalog.apply_to_drone(preset_drone, Global.drone_preset)
		_model_root = preset_drone.get_node_or_null("DroneModel") as Node3D

	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null:
		cam.cull_mask = 1
		cam.current = true
	_attach_fpv_rig()
	_setup_fpv_camera_for_preset()
	_setup_multi_cameras()
	_setup_warhead_sensor()
	# Apply the combat-FPV camera lift after the preset has placed the lens.
	_refresh_model_visibility()

	_set_load_progress(83.0,
			"РОЗМІЩЕННЯ ТЕХНІКИ ТА ЦІЛЕЙ…" if not MenuUI.is_english() else "SPAWNING UNITS & TARGETS…")
	if frontline_map == "":
		_build_valley_props()
	else:
		_build_frontline_props()
		if Global.play_mode == Global.PlayMode.COMBAT \
				and frontline_map != "oilrig" \
				and not OS.has_environment("QA_NO_AMBIENT"):
			var ambient = AmbientBattleScript.new()
			ambient.name = "AmbientBattle"
			ambient.map_name = frontline_map
			ambient.drone = get_node_or_null("Drone")
			var qlvl := QualityManager.get_active_level()
			ambient.rate_scale = 2.4 if qlvl == QualityManager.Level.LOW else (1.5 if qlvl == QualityManager.Level.MEDIUM else 1.0)
			add_child(ambient)
	if not OS.has_environment("QA_NO_AMBIENT") and get_node_or_null("LivingWorld") == null:
		_living_world = LivingWorldScript.new()
		_living_world.name = "LivingWorld"
		preload("res://scripts/util/map_ambience_player.gd").attach(self, frontline_map if frontline_map != "" else "ruins", -11.0)
		add_child(_living_world)
		_living_world.call("setup", frontline_map, get_node_or_null("Drone") as Node3D,
				QualityManagerScript.get_active_level(), _ground_y)
	var t_props_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	# Valley closed scenic railway loop, moving train, and railway station
	if frontline_map == "":
		ValleySceneBuilderScript.build_railway_loop_and_train(self, _ground_y)
		ValleySceneBuilderScript.build_railway_station(self, Vector3(0.0, _ground_y, -152.0))
		if not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
			var valley_upgrader = load("res://scripts/util/material_upgrader.gd")
			if valley_upgrader != null:
				for node_name in ["IndustrialComplex", "ConcretePipePark", "CombatFortifications", "RailwayStation"]:
					var target_node := get_node_or_null(node_name) as Node3D
					if target_node != null:
						valley_upgrader.apply_arch_weathering(target_node, "legacy", null, 400.0, _ground_y, true)
	await _maybe_yield_load(88.0,
			"ОПТИМІЗАЦІЯ ГРАФІКИ…" if not MenuUI.is_english() else "OPTIMIZING GRAPHICS…")
	var sun_restore := get_node_or_null("Sun") as DirectionalLight3D
	if sun_restore != null and is_instance_valid(sun_restore) and _render_suspended_for_load:
		sun_restore.shadow_enabled = _saved_sun_shadow_enabled and not OS.has_environment("QA_NO_SHADOW")
		_sun_shadow_restored = true
	_upgrade_environment()
	QualityManagerScript.apply_to_scene(self)
	_tune_map_environment()
	_setup_fpv_camera_for_preset()
	_refresh_model_visibility()
	var t_gfx_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	await _maybe_yield_load(92.0,
			"ПІДГОТОВКА HUD ТА АУДІО…" if not MenuUI.is_english() else "PREPARING HUD & AUDIO…")
	if (Global.play_mode == Global.PlayMode.COMBAT or Global.combat_training) \
			and not _session_combat_sfx_warmed:
		_session_combat_sfx_warmed = true
		CombatSfx.prewarm()
	_init_airframe_reserve()
	_setup_hud()
	_kill_cam = ReconKillCamScript.new()
	_kill_cam.name = "ReconKillCamDirector"
	add_child(_kill_cam)
	_setup_training_ghost()
	if Global.play_mode == Global.PlayMode.COMBAT \
			or (Global.play_mode == Global.PlayMode.TRAINING and Global.combat_training):
		var markers_script = load("res://scripts/util/objective_markers.gd")
		if markers_script != null:
			var markers = markers_script.new()
			markers.name = "ObjectiveMarkers"
			_hud.add_child(markers)
			markers.setup(self)
	_setup_drone_weapon()
	if _has_bomb_sight():
		call_deferred("_setup_bomber_systems")
	_setup_reb()
	_setup_tactical_ops_v21()
	_setup_update3_systems()
	_update_hud()
	_setup_weather()
	# Weather initializes the environment, so apply saved light settings afterwards.
	var saved_tod := clampi(int(GameSettings.hud_config.get("time_of_day_preset", 0)), 0, 3)
	if saved_tod > 0 and Global.special_mission not in [5, 12] and _weather != 3:
		_day_night_cycle.set_preset(saved_tod)
	_setup_vision_overlay()
	_apply_osd_colors()
	var t_hud_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	await _maybe_yield_load(94.0,
			"ЗАПУСК МІСІЇ…" if not MenuUI.is_english() else "LAUNCHING MISSION…")
	var has_loading_ov := get_tree() != null and get_tree().root != null \
			and get_tree().root.get_node_or_null("GlobalLoadingOverlay") != null
	if not _is_mobile_prewarm_os() and _render_suspended_for_load and has_loading_ov:
		# Reveal world only while GlobalLoadingOverlay covers the viewport so
		# desktop PrewarmCamera sees real geometry without flashing an unbuilt scene.
		visible = true
		if _map_root != null and is_instance_valid(_map_root):
			_map_root.visible = true
		var gnd_pw := get_node_or_null("Ground") as Node3D
		if gnd_pw != null and is_instance_valid(gnd_pw):
			gnd_pw.visible = _saved_ground_visible
			var fg_pw := gnd_pw.get_node_or_null("MeshInstance3D") as VisualInstance3D
			if fg_pw != null:
				fg_pw.visible = false
	if not _defer_loading_dismiss:
		await _dismiss_global_loading_overlay()
		if not is_inside_tree() or not is_instance_valid(self):
			return
	else:
		_set_load_progress(97.0,
				"ПІДГОТОВКА ОСВІТЛЕННЯ…" if not MenuUI.is_english() else "PREPARING LIGHTING…")
		ReflectionProbeStaggerScript.activate_deferred_post_load(self, get_tree())
		_set_load_progress(98.0,
				"ФІНАЛІЗАЦІЯ СЦЕНИ…" if not MenuUI.is_english() else "FINALIZING SCENE…")
	var t_prewarm_ms := Time.get_ticks_msec() - t_step
	t_step = Time.get_ticks_msec()
	# Mission entry always shows the flight HUD.  A stale "OSD off" from an
	# earlier session used to hide every label after returning from the menu.
	_osd_visible = true
	GameSettings.hud_config["osd"] = true
	_apply_osd()
	if Global.play_mode == Global.PlayMode.COMBAT and Global.chain_briefing_pending:
		Global.chain_briefing_pending = false
		call_deferred("_show_chain_briefing")
	if OS.has_environment("DRONE_CLEAN_SHOT"):
		_osd_visible = false
		_apply_osd()
		for cname in ["Help", "FPVOverlay", "CombatHUD"]:
			var cnode := get_node_or_null(cname)
			if cnode is CanvasLayer:
				(cnode as CanvasLayer).visible = false
			elif cnode is CanvasItem:
				(cnode as CanvasItem).visible = false
	_setup_audio()
	if _is_mobile_runtime() and DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	var vp_main := get_viewport()
	if vp_main != null and not vp_main.size_changed.is_connected(_on_viewport_size_changed):
		vp_main.size_changed.connect(_on_viewport_size_changed)
	call_deferred("_auto_hide_help")

	if OS.has_environment("DRONE_HYDRO_RAM_TEST"):
		call_deferred("_setup_hydro_ram_test")

	print("[BigLevel] ready complete mode=", Global.play_mode,
			" flytest=", OS.has_environment("DRONE_FLYTEST"))
	var t_op_start := Time.get_ticks_msec()
	var use_op_launch := _should_use_operator_launch()
	_set_load_progress(99.0,
			("ПІДГОТОВКА ОПЕРАТОРА ДО СТАРТУ…" if use_op_launch else "ПІДГОТОВКА КАМЕРИ ДРОНА…") if not MenuUI.is_english() \
			else ("PREPARING OPERATOR LAUNCH…" if use_op_launch else "PREPARING FPV CAMERA…"))
	_start_operator_launch()
	var stray_pw := get_node_or_null("PrewarmCamera")
	if stray_pw != null and is_instance_valid(stray_pw):
		stray_pw.queue_free()
	if not is_operator_launch_active() and _should_use_catapult_launch():
		_setup_or_reset_catapult()
	var catapult_cam_active := _catapult_launch != null and is_instance_valid(_catapult_launch) \
			and _catapult_launch.has_method("is_controlling_camera") \
			and bool(_catapult_launch.call("is_controlling_camera"))
	if not is_operator_launch_active() and not catapult_cam_active:
		var ready_drone := get_node_or_null("Drone") as Node3D
		if ready_drone != null:
			ready_drone.visible = true
		var ready_cam := get_node_or_null("Drone/FPVCamera") as Camera3D
		if ready_cam != null:
			ready_cam.current = true
	var t_op_ms := Time.get_ticks_msec() - t_op_start
	var t_total_ms := Time.get_ticks_msec() - t_ready_start
	print("[LOAD_TIMING] BigLevel map=%s total=%dms map=%dms probe=%dms place=%dms grass=%dms props=%dms gfx=%dms hud=%dms prewarm=%dms op_launch=%dms" % [
		map_timing_id, t_total_ms, t_map_ms, t_probe_ms, t_place_ms, t_grass_ms, t_props_ms, t_gfx_ms, t_hud_ms, t_prewarm_ms, t_op_ms])
	_set_load_progress(100.0,
			"ГОТОВО ДО ВИЛЬОТУ" if not MenuUI.is_english() else "READY FOR TAKEOFF")
	_set_loading_render_suspended(false)
	is_level_ready = true
	level_load_completed.emit()
	if _pending_unmanaged_overlay_dismiss:
		_pending_unmanaged_overlay_dismiss = false
		var tree_end := get_tree()
		if tree_end != null:
			await tree_end.process_frame
			if not is_inside_tree() or not is_instance_valid(self):
				return
			var unmanaged_ov := tree_end.root.get_node_or_null("GlobalLoadingOverlay")
			if unmanaged_ov != null and is_instance_valid(unmanaged_ov) \
					and not bool(unmanaged_ov.get_meta("managed_by_async_loader", false)):
				unmanaged_ov.queue_free()
			Audio.finish_map_load(0.35)
	if OS.has_environment("DRONE_HIDE_NODE"):
		var hide_path := OS.get_environment("DRONE_HIDE_NODE")
		var hide_node := get_node_or_null(hide_path)
		if hide_node is Node3D:
			(hide_node as Node3D).visible = false
			print("[BigLevel] QA hid node ", hide_path)
	if OS.has_environment("DRONE_GFX_AUDIT"):
		call_deferred("_run_gfx_audit")
	if OS.has_environment("DRONE_BOMBER_TEST"):
		call_deferred("_bomber_qa_demo")
	if OS.has_environment("DRONE_DIAG"):
		_test_frames = 0
		_diag_on = true
	if OS.has_environment("DRONE_SHOW_DIAG"):
		_diag_on = true
	if OS.has_environment("DRONE_AUTOTEST"):
		_run_autotest()
	elif OS.has_environment("DRONE_MISSION_DEMO"):
		call_deferred("_mission_demo")
	elif OS.has_environment("DRONE_FULLTEST"):
		call_deferred("_full_test")
	elif OS.has_environment("DRONE_DROP_DEMO"):
		call_deferred("_drop_demo")
	elif OS.has_environment("DRONE_WINDOW_DEMO"):
		call_deferred("_window_demo")
	elif OS.has_environment("DRONE_CRANE_DEMO"):
		call_deferred("_crane_demo")
	elif OS.has_environment("DRONE_EXPLOSION_DEMO"):
		call_deferred("_explosion_demo")
	elif OS.has_environment("DRONE_STATION_DEMO"):
		call_deferred("_station_demo")
	elif OS.has_environment("DRONE_PAUSE_DEMO"):
		call_deferred("_pause_demo")
	elif OS.has_environment("DRONE_PAUSE_TEST"):
		call_deferred("_pause_test")
	elif OS.has_environment("DRONE_SHOT_TEST"):
		call_deferred("_shot_test")
	elif OS.has_environment("DRONE_FLYTEST"):
		call_deferred("_fly_test")
	elif OS.has_environment("DRONE_STABILITY_TEST"):
		call_deferred("_stability_test")
	elif OS.has_environment("DRONE_PAYLOAD_TEST"):
		call_deferred("_payload_test")
	elif OS.has_environment("DRONE_KAMIKAZE_TEST"):
		call_deferred("_kamikaze_contact_test")
	elif OS.has_environment("DRONE_DROP_TEST"):
		call_deferred("_payload_drop_qa_test")
	elif OS.has_environment("DRONE_RETRY_TEST"):
		call_deferred("_retry_test")


## QA: activates the warhead on a kamikaze preset and verifies the drone is
## taken out and respawned with a fresh payload.
func _payload_test() -> void:
	await get_tree().create_timer(2.5).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	var p := DroneCatalog.preset(Global.drone_preset)
	print("[PAYLOADTEST] preset=", Global.drone_preset, " enabled=", _payload_enabled,
			" has_drop=", bool(p.get("has_drop", false)),
			" payload=", int(p.get("payload", 0)))
	_activate_fpv_payload()
	await get_tree().process_frame
	print("[PAYLOADTEST] after activation dropped=", _payload_dropped,
			" visible=", d.visible if d != null else "null",
			" freeze=", d.freeze if d != null else "null")
	await get_tree().create_timer(3.8).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	print("[PAYLOADTEST] after respawn dropped=", _payload_dropped,
			" visible=", d.visible if d != null else "null")
	get_tree().quit()


## QA: verifies a dropper's payload actually leaves the pylon, is a physical
## RigidBody3D, and consumes one round from the authoritative ammo counter.
func _payload_drop_qa_test() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		print("[DROPTEST] FAIL no drone")
		get_tree().quit(1)
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	var has_drop := bool(p.get("has_drop", false))
	var before := _ammo_count()
	print("[DROPTEST] preset=", Global.drone_preset,
			" has_drop=", has_drop, " ammo_before=", before)
	if not has_drop or before <= 0:
		print("[DROPTEST] FAIL not a dropper")
		get_tree().quit(1)
		return
	var ground := _spawn_ground_height(d.global_position.x, d.global_position.z)
	d.freeze = true
	d.global_position = Vector3(d.global_position.x, ground + 25.0,
			d.global_position.z)
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	d.flight_controller.request_arm(true)
	var radio := get_node_or_null("RadioController")
	if radio != null:
		radio.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("[DROPTEST] armed=", d.flight_controller.state_armed,
			" agl=", roundf((d.global_position.y - ground) * 10.0) / 10.0)
	# Exercise the polled-edge path used by a latching AUX switch.  No timer is
	# involved: the first physics tick after the action edge must release it.
	Input.action_press("deploy_payload")
	await get_tree().physics_frame
	Input.action_release("deploy_payload")
	await get_tree().create_timer(0.25).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var payloads := 0
	for child in get_children():
		if child is Payload:
			payloads += 1
	var after := _ammo_count()
	# Second release uses a real InputEventAction (key/button path) instead of
	# the polled edge, proving the two input paths do not double-drop.
	await get_tree().create_timer(1.1).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var mid := _ammo_count()
	var press := InputEventAction.new()
	press.action = "deploy_payload"
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().physics_frame
	var release := InputEventAction.new()
	release.action = "deploy_payload"
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().create_timer(0.25).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var after_event := _ammo_count()
	var ok := payloads > 0 and after == before - 1 \
			and after_event == mid - 1
	print("[DROPTEST] payload_nodes=", payloads, " ammo_after=", after,
			" poll_drop=", before - after,
			" event_drop=", mid - after_event,
			" result=", "PASS" if ok else "FAIL")
	print("[DROPTEST] RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## QA: verifies both halves of the strike-airframe rule:
##   1. a gentle touchdown with the landing assist does NOT detonate;
##   2. a hard 16 m/s body contact DOES initiate the integrated warhead.
func _kamikaze_contact_test() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		print("[KAMTEST] FAIL no drone")
		get_tree().quit(1)
		return
	print("[KAMTEST] preset=", Global.drone_preset,
			" payload_enabled=", _payload_enabled,
			" kamikaze=", bool(DroneCatalog.preset(Global.drone_preset).get(
					"kamikaze", false)))
	if not _payload_enabled:
		print("[KAMTEST] FAIL no armed airframe")
		get_tree().quit(1)
		return
	var ground := _spawn_ground_height(d.global_position.x, d.global_position.z)
	# Deterministic QA: the physical radio would overwrite the synthetic
	# throttle/attitude each frame.
	var radio := get_node_or_null("RadioController")
	if radio != null:
		radio.set_physics_process(false)
	d.freeze = false
	d.flight_controller.request_arm(true)
	await get_tree().physics_frame
	# Gentle touchdown: throttle 0 lets the landing assist cushion the fall.
	d.global_position = Vector3(d.global_position.x, ground + 5.0,
			d.global_position.z)
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	d.flight_controller.input = [0.0, 0.0, 0.0, 0.0]
	await get_tree().create_timer(1.8).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var gentle_ok := not _payload_dropped
	print("[KAMTEST] gentle_touchdown_detonated=", _payload_dropped,
			" result=", "PASS" if gentle_ok else "FAIL")
	# Hard contact: a 22 m/s lateral strike into a temporary concrete test
	# wall.  Using a wall instead of the ground avoids the rotor ground-effect
	# cushion, which can flare a real quad down to <1 m/s right above grass.
	if not d.flight_controller.state_armed:
		d.flight_controller.request_arm(true)
	d.freeze = false
	d.global_position = Vector3(d.global_position.x, ground + 18.0,
			d.global_position.z)
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	d.flight_controller.input = [0.30, 0.0, 0.0, 0.0]
	print("[KAMTEST] pre_strike pos=", d.global_position,
			" freeze=", d.freeze, " armed=", d.flight_controller.state_armed)
	var wall := StaticBody3D.new()
	wall.name = "QaKamikazeWall"
	wall.collision_layer = 1
	wall.collision_mask = 1
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(10.0, 10.0, 1.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	var wall_mesh := MeshInstance3D.new()
	var wall_mesh_box := BoxMesh.new()
	wall_mesh_box.size = Vector3(10.0, 10.0, 1.0)
	wall_mesh.mesh = wall_mesh_box
	wall_mesh.material_override = FrontlineTerrainScript._pbr(
			"hall_concrete", Color(0.6, 0.6, 0.58), 0.2)
	wall.add_child(wall_mesh)
	wall.position = Vector3(d.global_position.x, d.global_position.y,
			d.global_position.z - 8.0)
	add_child(wall)
	await get_tree().physics_frame
	d.linear_velocity = Vector3(0.0, 0.0, -22.0)
	for _i in range(5):
		await get_tree().create_timer(0.1).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		print("[KAMTEST] strike_sample y=",
				roundf(d.global_position.y * 10.0) / 10.0,
				" z=", roundf(d.global_position.z * 10.0) / 10.0,
				" vz=", roundf(d.linear_velocity.z * 10.0) / 10.0,
				" last_speed=", roundf(_drone_last_speed * 10.0) / 10.0,
				" armed=", d.flight_controller.state_armed,
				" airborne=", (d.get("_was_airborne") == true))
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if is_instance_valid(wall):
		wall.queue_free()
	var hard_ok := _payload_dropped and not d.visible
	print("[KAMTEST] hard_contact_detonated=", _payload_dropped,
			" drone_hidden=", not d.visible,
			" result=", "PASS" if hard_ok else "FAIL")
	print("[KAMTEST] RESULT ", "PASS" if gentle_ok and hard_ok else "FAIL")
	get_tree().quit(0 if gentle_ok and hard_ok else 1)


## QA: really arm and spin up the motors, then report how much the drone climbs.
## Uses a Timer (not awaits) so a freed coroutine cannot silently stop it.
func _fly_test() -> void:
	print("[FLYTEST] enter preset=", Global.drone_preset)
	var d := get_node_or_null("Drone") as Drone
	var radio := get_node_or_null("RadioController")
	if d == null:
		print("[FLYTEST] FAIL no drone")
		get_tree().quit()
		return
	_place_drone_over_ground()
	# Let the teleport settle in the physics server before unfreezing; arming in
	# the same frame as the transform assignment makes Bullet/Godot integrate
	# from a stale state and flings the body across the map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	d.flight_controller.request_arm(true)
	if radio != null:
		# Heavy Li-ion bombers need far more than 65% just to hover.  Pick a
		# throttle that is ~10% above the preset's theoretical hover point.
		var twr := float(DroneCatalog.preset(Global.drone_preset).get("twr", 2.0))
		var hover_throttle := 0.45 + 0.55 * sqrt(1.0 / maxf(twr, 1.0))
		radio.test_throttle = clampf(hover_throttle + 0.10, 0.60, 0.95)
	var timer := Timer.new()
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(timer)
	timer.wait_time = 0.5
	timer.timeout.connect(_fly_test_tick)
	timer.start()
	_fly_ticks = 0
	_fly_y0 = d.global_position.y
	print("[FLYTEST] preset=", Global.drone_preset, " name=",
			DroneCatalog.preset(Global.drone_preset)["name"], " mass=", d.mass,
			" armed=", d.flight_controller.state_armed, " y0=", roundf(_fly_y0 * 100.0) / 100.0)


var _fly_ticks := 0
var _fly_y0 := 0.0
var _fly_max := 0.0


func _fly_test_tick() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		print("[FLYTEST] drone gone")
		get_tree().quit()
		return
	_fly_ticks += 1
	_fly_max = maxf(_fly_max, d.global_position.y)
	print("[FLYTEST]  t=", 0.5 * _fly_ticks,
			" y=", roundf(d.global_position.y * 100.0) / 100.0,
			" vy=", roundf(d.linear_velocity.y * 10.0) / 10.0,
			" rpm=", roundf(d.motors[0].get_rpm()))
	if _fly_ticks >= 10:
		var rise := _fly_max - _fly_y0
		print("[FLYTEST] rise=", roundf(rise * 100.0) / 100.0, "m ",
				"PASS" if rise > 3.0 else "FAIL")
		get_tree().quit()


## QA: hold a roll stick, release it and measure whether LEVEL mode settles or
## keeps rocking (the old "seesaw"). Prints the envelope and a PASS/FAIL.
func _stability_test() -> void:
	var d := get_node_or_null("Drone") as Drone
	var radio := get_node_or_null("RadioController")
	if d == null or radio == null:
		print("[STABILITY] FAIL setup")
		get_tree().quit()
		return
	_place_drone_over_ground()
	await get_tree().physics_frame
	await get_tree().physics_frame
	d.flight_controller.request_arm(true)
	radio.test_throttle = 0.55
	await get_tree().create_timer(1.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var stick := 0.6
	if OS.has_environment("DRONE_STAB_STICK"):
		stick = clampf(float(OS.get_environment("DRONE_STAB_STICK")), 0.05, 1.0)
	var hold := 0.8
	if OS.has_environment("DRONE_STAB_HOLD"):
		hold = clampf(float(OS.get_environment("DRONE_STAB_HOLD")), 0.2, 4.0)
	radio.test_roll = stick
	await get_tree().create_timer(hold).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	radio.test_roll = 0.0
	var release_roll := rad_to_deg(d.flight_controller.angles.z)
	print("[STABILITY] released at roll=", roundf(release_roll * 10.0) / 10.0)
	var prev_rate := 0.0
	var reversals := 0
	var samples: Array[float] = []
	for i in range(40):
		await get_tree().create_timer(0.1).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		var roll := rad_to_deg(d.flight_controller.angles.z)
		var rate := rad_to_deg(d.flight_controller.ang_vel.z)
		samples.append(absf(roll))
		if i > 2 and signf(rate) != 0.0 and signf(prev_rate) != 0.0 \
				and signf(rate) != signf(prev_rate) and absf(rate) > 3.0:
			reversals += 1
		prev_rate = rate
		if i % 5 == 0:
			print("[STABILITY]  t=", (i + 1) * 0.1, " roll=",
					roundf(roll * 10.0) / 10.0, " rate=", roundf(rate * 10.0) / 10.0)
	var late_peak := 0.0
	for i in range(20, samples.size()):
		late_peak = maxf(late_peak, samples[i])
	var ok := late_peak < 12.0 and reversals <= 8
	print("[STABILITY] late_peak=", roundf(late_peak * 10.0) / 10.0,
			"deg reversals=", reversals, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## QA: finish a run, press retry (full scene reload), then arm with a fresh
## Space-equivalent. This is the exact path that used to leave the drone dead.
func _retry_test() -> void:
	if _retry_test_round == 0:
		_retry_test_round = 1
		await get_tree().create_timer(1.0).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_mission_started = true
		_finish_mission("RETRY TEST")
		await get_tree().create_timer(0.8).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		print("[RETRYTEST] first run paused=", get_tree().paused,
				" results_visible=", _results != null and _results.visible)
		_on_retry_pressed()
		return
	# Second run after reload.
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	var radio := get_node_or_null("RadioController")
	var paused_now := get_tree().paused
	var d0 := d
	if d != null:
		d.flight_controller.request_arm(true)
	if radio != null:
		radio.set("test_throttle", 0.65)
	await get_tree().create_timer(0.8).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var armed: bool = d0 != null and d0.flight_controller.state_armed
	if radio != null:
		radio.set("test_throttle", -1.0)
	var ok := not paused_now and armed and _mission_started
	print("[RETRYTEST] reloaded paused=", paused_now, " armed=", armed,
			" mission_started=", _mission_started, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _pause_test() -> void:
	var timer := Timer.new()
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.one_shot = true
	add_child(timer)
	timer.start(0.6)
	await timer.timeout
	get_tree().paused = true
	if pause_menu != null:
		if pause_menu.has_method("show_menu"):
			pause_menu.show_menu(true)
		else:
			pause_menu.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	timer.start(0.4)
	await timer.timeout
	var ev := InputEventAction.new()
	ev.action = "pause_menu"
	ev.pressed = true
	Input.parse_input_event(ev)
	timer.start(0.4)
	await timer.timeout
	var visible_now: Variant = pause_menu.visible if pause_menu != null else false
	var ok := not get_tree().paused and not bool(visible_now)
	print("[PAUSETEST] paused_after_esc=", get_tree().paused, " menu_visible=", visible_now)
	print("[PAUSETEST] ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _pause_demo() -> void:
	await get_tree().create_timer(1.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if pause_menu != null:
		if OS.has_environment("DRONE_QUAD_DEMO"):
			pause_menu.call("_on_quad_pressed")
		else:
			pause_menu.visible = true


## The keyboard reference strip is useful on the first launch but becomes
## clutter immediately. Hide it after a few seconds; arming hides it too.
func _auto_hide_help() -> void:
	await get_tree().create_timer(9.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var help := get_node_or_null("Help")
	if help is CanvasLayer:
		(help as CanvasLayer).visible = false


func _setup_input() -> void:
	Controls.load_input_map()
	Controls.ensure_active_joypad()
	Controls.make_joypad_events_global()
	# The radio controller may have finished _ready before the saved map was
	# loaded; refresh it so switches/axis buttons work immediately.
	var radio := get_node_or_null("RadioController")
	if radio != null and radio.has_method("refresh_bindings"):
		radio.call("refresh_bindings")
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	Controls.ensure_active_joypad()
	Controls.make_joypad_events_global()
	var radio := get_node_or_null("RadioController")
	if radio != null and radio.has_method("_setup_radio"):
		radio.call_deferred("_setup_radio")


func _drop_demo() -> void:
	await get_tree().create_timer(3.4).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_drop_fpv_payload()


func _mission_demo() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_mission_started = true
	_mission_time = 83.42
	_score = 1850
	if Global.play_mode == Global.PlayMode.TRAINING:
		_rings_passed = _rings_total
	_finish_mission(_txt("ДЕМО", "DEMO"))


func _window_demo() -> void:
	pass


func _crane_demo() -> void:
	pass


func _explosion_demo() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d != null:
		d.freeze = true
		d.global_position = Vector3(0.0, _ground_y + 7.0, 11.5)
		d.rotation = Vector3(deg_to_rad(-24.0), 0.0, 0.0)

	var v_node := _add_vehicle(VEHICLE.Kind.TANK, [Vector3(0.0, _ground_y, 0.0)], 0.0, false, 320.0, 300)
	if v_node != null:
		v_node.global_position = Vector3(0.0, _ground_y, 0.0)

	await get_tree().create_timer(0.4).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var payload: Payload = PayloadScript.acquire(self, Vector3(0.0, _ground_y + 5.5, 1.2),
			Vector3(0.0, -11.0, -2.0), {"damage": 500.0, "blast_radius": 10.0})
	if payload == null:
		return


# ------------------------------------------------------------------ visuals
var _tint := Color(0.5, 0.45, 0.3)


func _biome() -> Dictionary:
	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			return {"ground": Color(0.55, 0.75, 0.50),
					"built": Color(0.92, 0.92, 0.90),
					"rock": Color(0.62, 0.70, 0.58),
					"top": Color(0.16, 0.34, 0.62),
					"horizon": Color(0.72, 0.80, 0.86),
					"fog": Color(0.80, 0.86, 0.90)}
		Global.PlayMode.TRAINING:
			return {"ground": Color(0.55, 0.75, 0.50),
					"built": Color(0.92, 0.92, 0.90),
					"rock": Color(0.62, 0.70, 0.58),
					"top": Color(0.16, 0.34, 0.62),
					"horizon": Color(0.72, 0.80, 0.86),
					"fog": Color(0.80, 0.86, 0.90)}
		_:
			return {"ground": Color(0.58, 0.68, 0.40),
					"built": Color(0.90, 0.88, 0.82),
					"rock": Color(0.64, 0.66, 0.52),
					"top": Color(0.18, 0.28, 0.46),
					"horizon": Color(0.86, 0.84, 0.72),
					"fog": Color(0.84, 0.84, 0.74)}


func _upgrade_environment() -> void:
	var mid := _get_current_map_id()
	var skip_default_sky := not frontline_map.is_empty() \
			or (mid in ["promzona_plavni", "airport", "ruins", "lis_forest_freestyle", "oilrig"])
	VisualEnhancer.apply_to_scene(self, false, skip_default_sky)


## Per-map atmosphere: the same reference grade, tuned so the four maps do not
## look like the same weather.  Runs after QualityManager so the profile's
## volumetric/shadow settings stay authoritative.
func _tune_map_environment() -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env := we.environment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	# Mobile/iOS/MOBILE_UI: the map-specific grade below must not re-enable any
	# screen-space effect or SDFGI on a renderer that cannot run them.  Bias the
	# key light enough to keep tarmac and ruins free of shadow-acne striping.
	var is_mobile_env := RenderingServer.get_current_rendering_method() == "mobile" \
			or MenuUI.is_mobile_ui() or OS.has_feature("mobile") \
			or OS.get_name() == "iOS"
	if is_mobile_env:
		env.sdfgi_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		if sun != null:
			sun.shadow_bias = 0.042
			sun.shadow_normal_bias = 0.90
			sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, 420.0)
	if sun != null:
		sun.shadow_bias = clampf(maxf(sun.shadow_bias, 0.11), 0.10, 0.18)
		sun.shadow_normal_bias = clampf(maxf(sun.shadow_normal_bias, 1.65), 1.40, 2.20)
	if QualityManager.get_active_level() != QualityManager.Level.LOW:
		env.adjustment_enabled = true
		env.adjustment_brightness = 1.0
		env.adjustment_contrast = 1.06
		env.adjustment_saturation = 1.08

	if frontline_map.is_empty():
		# Legacy Valley map: preserve authored sky/sun while sharpening terrain silhouette
		# readability with a cool opposing fill and soft valley height fog.
		env.fog_enabled = true
		env.fog_height = _ground_y + 18.0
		env.fog_height_density = 0.0065
		env.fog_aerial_perspective = maxf(env.fog_aerial_perspective, 0.35)
		if OS.get_name() == "iOS" or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"):
			env.glow_enabled = QualityManager.get_active_level() >= QualityManager.Level.MEDIUM and not QualityManager.is_eco_mode()
		var old_vfill := get_node_or_null("FillLight")
		if old_vfill != null:
			old_vfill.queue_free()
		QualityManager.align_sky_to_sun(env, sun)
		_sync_terrain_and_water_shaders(sun)
		return

	var fog_h := _ground_y + 16.0
	var fog_h_dens := 0.0085
	var fill_col := Color(0.57, 0.70, 0.89)
	var fill_energy := 0.28
	var amb_col := Color(0.46, 0.58, 0.78)
	var bg_energy := 1.0
	var contrast := 1.08
	var saturation := 1.10
	match frontline_map:
		"industrial":
			env.fog_light_color = Color(0.58, 0.64, 0.72)
			env.fog_light_energy = 0.48
			env.fog_density = 0.00024
			env.fog_aerial_perspective = 0.44
			env.volumetric_fog_density = 0.0011
			env.ambient_light_energy = 0.96
			env.ambient_light_sky_contribution = 0.76
			env.tonemap_exposure = 1.20
			env.glow_intensity = 0.22
			amb_col = Color(0.46, 0.53, 0.64)
			bg_energy = 1.02
			contrast = 1.04
			saturation = 1.04
			fog_h = _ground_y + 15.0
			fog_h_dens = 0.0095
			fill_col = Color(0.54, 0.66, 0.86)
			fill_energy = 0.56
			if sun != null:
				sun.rotation_degrees = Vector3(-34.0, 62.0, 0.0)
				sun.light_energy = 2.95
				sun.light_color = Color(0.95, 0.84, 0.72)
				sun.light_volumetric_fog_energy = 3.4
		"promzona_plavni":
			# Crisp sunlit Ukrainian Dnipro morning industrial-marsh grade: warm low sun,
			# subtle mist hugging water & marsh basin, rich reflections, AgX LUT.
			env.fog_light_color = Color(0.76, 0.83, 0.89)
			env.fog_light_energy = 0.72
			env.fog_sun_scatter = 0.24
			env.fog_density = 0.00028
			env.fog_aerial_perspective = 0.48
			env.volumetric_fog_density = 0.0
			env.ambient_light_energy = 0.90
			env.ambient_light_sky_contribution = 0.78
			env.tonemap_exposure = 1.02
			env.adjustment_enabled = true
			amb_col = Color(0.56, 0.68, 0.82)
			bg_energy = 1.06
			contrast = 1.08
			saturation = 1.10
			fog_h = _ground_y - 0.35
			fog_h_dens = 0.016
			fill_col = Color(0.60, 0.74, 0.92)
			fill_energy = 0.26
			if sun != null:
				sun.rotation_degrees = Vector3(-24.0, 48.0, 0.0)
				sun.light_energy = 2.95
				sun.light_color = Color(1.0, 0.90, 0.74)
				sun.light_volumetric_fog_energy = 0.0
		"village":
			env.fog_light_color = Color(0.77, 0.76, 0.68)
			env.fog_light_energy = 0.52
			env.fog_density = 0.00016
			env.fog_aerial_perspective = 0.36
			env.volumetric_fog_density = 0.0010
			env.ambient_light_energy = 0.96
			env.ambient_light_sky_contribution = 0.76
			env.tonemap_exposure = 1.18
			amb_col = Color(0.48, 0.59, 0.76)
			bg_energy = 1.06
			contrast = 1.04
			saturation = 1.10
			fog_h = _ground_y + 17.0
			fog_h_dens = 0.0075
			fill_col = Color(0.58, 0.70, 0.90)
			fill_energy = 0.54
			if sun != null:
				sun.rotation_degrees = Vector3(-36.0, 42.0, 0.0)
				sun.light_energy = 3.10
				sun.light_color = Color(1.0, 0.90, 0.72)
				sun.light_volumetric_fog_energy = 3.2
		"steppe":
			env.fog_light_color = Color(0.86, 0.78, 0.62)
			env.fog_light_energy = 0.56
			env.fog_density = 0.00015
			env.fog_aerial_perspective = 0.34
			env.volumetric_fog_density = 0.0011
			env.ambient_light_energy = 0.94
			env.ambient_light_sky_contribution = 0.74
			env.tonemap_exposure = 1.18
			amb_col = Color(0.56, 0.54, 0.44)
			bg_energy = 1.08
			contrast = 1.04
			saturation = 1.12
			fog_h = _ground_y + 14.0
			fog_h_dens = 0.0065
			fill_col = Color(0.58, 0.68, 0.86)
			fill_energy = 0.52
			if sun != null:
				sun.rotation_degrees = Vector3(-34.0, 50.0, 0.0)
				sun.light_energy = 3.15
				sun.light_color = Color(1.0, 0.85, 0.64)
				sun.light_volumetric_fog_energy = 3.5
		"lis_forest_freestyle":
			# Authored forest map: crisp daylight under CC0 Poly Haven sky panorama.
			var sky := env.sky
			var cc0_sky_path := "res://Assets/cc0_textures/kloofendal_48d_partly_cloudy_puresky.jpg"
			var hi_sky := QualityManager.level() >= QualityManager.Level.MEDIUM \
					and not (OS.get_name() == "iOS" or OS.has_feature("mobile") \
					or OS.has_environment("MOBILE_UI"))
			if sky != null:
				var sky_key := "cc0_puresky" if ResourceLoader.exists(cc0_sky_path) \
						else ("hi" if hi_sky else "compact")
				if not _forest_sky_materials.has(sky_key):
					var tex_path := cc0_sky_path if sky_key == "cc0_puresky" else (
							"res://Assets/textures/sky_mountains.png" if hi_sky \
							else "res://Assets/textures/sky_static.png")
					var tex := load(tex_path) as Texture2D
					if tex != null:
						var mat := PanoramaSkyMaterial.new()
						mat.panorama = tex
						mat.filter = true
						_forest_sky_materials[sky_key] = mat
				var fmat := _forest_sky_materials.get(sky_key) as PanoramaSkyMaterial
				if fmat != null:
					sky.sky_material = fmat
					sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
					sky.set_meta("lowspec_sky_sun_azimuth", 147.6 if hi_sky else 302.4)
			env.background_mode = Environment.BG_SKY
			env.background_energy_multiplier = 0.82
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.56, 0.56, 0.48)
			env.ambient_light_energy = 0.85
			env.ambient_light_sky_contribution = 0.25
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
			env.tonemap_exposure = 1.00
			env.tonemap_white = 5.8
			env.fog_enabled = true
			env.fog_light_color = Color(0.70, 0.76, 0.82)
			env.fog_light_energy = 0.55
			env.fog_density = 0.00040
			env.fog_aerial_perspective = 0.48
			env.volumetric_fog_enabled = false
			env.volumetric_fog_density = 0.0
			env.fog_height = _ground_y + 18.0
			env.fog_height_density = 0.0045
			env.adjustment_enabled = true
			env.adjustment_brightness = 1.02
			env.adjustment_contrast = 1.05
			env.adjustment_saturation = 1.08
			if OS.get_name() == "iOS" or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"):
				env.adjustment_contrast = 1.04
				env.adjustment_saturation = 1.10
				env.tonemap_exposure = 1.02
				env.ambient_light_energy = 0.88
			if sun != null:
				sun.rotation_degrees = Vector3(-26.0, 118.8, 0.0)
				sun.light_color = Color(1.0, 0.88, 0.72)
				sun.light_energy = 2.65
				sun.light_volumetric_fog_energy = 0.0
			var old_ffill := get_node_or_null("FillLight")
			if old_ffill != null:
				old_ffill.queue_free()
			QualityManager.align_sky_to_sun(env, sun)
			_sync_terrain_and_water_shaders(sun)
			return
		"wetlands":
			env.fog_light_color = Color(0.60, 0.72, 0.74)
			env.fog_light_energy = 0.58
			env.fog_density = 0.00028
			env.fog_aerial_perspective = 0.52
			env.volumetric_fog_density = 0.0016
			env.ambient_light_energy = 0.98
			env.ambient_light_sky_contribution = 0.78
			env.tonemap_exposure = 1.22
			amb_col = Color(0.42, 0.55, 0.58)
			bg_energy = 1.04
			contrast = 1.04
			saturation = 1.08
			fog_h = _ground_y + 12.5
			fog_h_dens = 0.0145
			fill_col = Color(0.52, 0.67, 0.84)
			fill_energy = 0.58
			if sun != null:
				sun.rotation_degrees = Vector3(-32.0, 38.0, 0.0)
				sun.light_energy = 2.90
				sun.light_color = Color(0.96, 0.86, 0.68)
				sun.light_volumetric_fog_energy = 3.5
	# Unified AGX grade + per-map Height Fog: high key-to-fill separation keeps
	# armour, trenches and bunkers sharp against grass and mud at FPV altitude.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 5.8
	env.tonemap_exposure = 1.00 if frontline_map == "promzona_plavni" else clampf(env.tonemap_exposure * 0.88, 0.96, 1.06)
	env.background_energy_multiplier = bg_energy
	env.ambient_light_color = amb_col
	env.fog_enabled = true
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0
	if frontline_map == "promzona_plavni":
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.00028
		env.fog_aerial_perspective = 0.48
		env.fog_height = fog_h
		env.fog_height_density = fog_h_dens
		env.fog_light_color = Color(0.76, 0.83, 0.89)
		env.fog_light_energy = 0.72
		env.fog_sun_scatter = 0.24
		env.tonemap_exposure = 1.02
		env.glow_enabled = QualityManager.get_active_level() >= QualityManager.Level.MEDIUM and not QualityManager.is_eco_mode()
		env.glow_hdr_threshold = 1.25
		env.glow_intensity = 0.24
		env.sdfgi_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
	else:
		env.fog_density = clampf(env.fog_density * 0.65, 0.00008, 0.00024)
		env.fog_height = fog_h
		env.fog_height_density = fog_h_dens * 0.72
		env.fog_aerial_perspective = maxf(env.fog_aerial_perspective, 0.45)
	env.ambient_light_energy = clampf(env.ambient_light_energy * 0.56, 0.44, 0.58)
	env.ambient_light_sky_contribution = clampf(env.ambient_light_sky_contribution, 0.60, 0.72)
	env.adjustment_enabled = true
	env.adjustment_contrast = contrast
	env.adjustment_saturation = saturation
	env.adjustment_brightness = 1.0
	if sun != null:
		sun.light_energy = clampf(sun.light_energy, 2.6, 3.35)
		if frontline_map == "promzona_plavni":
			sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, 320.0)
			if QualityManager.get_active_level() == QualityManager.Level.LOW or QualityManager.is_eco_mode():
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_split_1 = 0.10
				sun.directional_shadow_split_2 = 0.28
				sun.directional_shadow_split_3 = 0.58
			# Preserve anti-shadow-acne bias floor (c13b1e6f).
			sun.shadow_bias = clampf(maxf(sun.shadow_bias, 0.11), 0.11, 0.18)
			sun.shadow_normal_bias = clampf(maxf(sun.shadow_normal_bias, 1.65), 1.65, 2.20)
		var mtn := get_node_or_null("FrontlineTerrain/MountainBackdrop") as MeshInstance3D
		if mtn != null and mtn.material_override is ShaderMaterial:
			var mmat := mtn.material_override as ShaderMaterial
			mmat.set_shader_parameter("sun_dir", sun.basis.z.normalized())
			mmat.set_shader_parameter("sun_scatter_color", sun.light_color)
			mmat.set_shader_parameter("night_dim", 1.0)
	var old_fill := get_node_or_null("FillLight")
	if old_fill != null:
		old_fill.queue_free()
	var prom_fill := get_node_or_null("PromzonaSkyFill") as DirectionalLight3D
	if frontline_map == "promzona_plavni":
		if prom_fill == null:
			prom_fill = DirectionalLight3D.new()
			prom_fill.name = "PromzonaSkyFill"
			add_child(prom_fill)
		prom_fill.rotation_degrees = Vector3(-42.0, -132.0, 0.0)
		prom_fill.light_color = fill_col
		prom_fill.light_energy = fill_energy
		prom_fill.shadow_enabled = false
		prom_fill.directional_shadow_max_distance = 0.0
	elif prom_fill != null:
		prom_fill.queue_free()
	# Mobile daylight lift without flattening directional shadows.
	if OS.get_name() == "iOS" or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"):
		env.adjustment_contrast = clampf(contrast - 0.02, 1.0, 1.12)
		env.adjustment_saturation = clampf(saturation + 0.02, 1.0, 1.18)
		env.adjustment_brightness = 1.01
		env.tonemap_exposure = 1.02 if frontline_map == "promzona_plavni" else clampf(env.tonemap_exposure + 0.02, 1.00, 1.08)
		env.ambient_light_energy = clampf(env.ambient_light_energy + 0.04, 0.50, 0.62)
		env.ambient_light_color = amb_col
	QualityManager.align_sky_to_sun(env, sun)
	_sync_terrain_and_water_shaders(sun)


func _sync_terrain_and_water_shaders(sun: DirectionalLight3D = null) -> void:
	# FrontlineTerrain is added as a child of the level, not under MapRoot, so
	# scanning MapRoot alone never reached the terrain/water materials and
	# rain_wetness stayed unset on every frontline map.  Scan both roots.
	var roots: Array[Node] = []
	if _map_root != null and is_instance_valid(_map_root):
		roots.append(_map_root)
	var ft_root := get_node_or_null("FrontlineTerrain")
	if ft_root != null and not roots.has(ft_root):
		roots.append(ft_root)
	if roots.is_empty():
		return
	if sun == null:
		sun = get_node_or_null("Sun") as DirectionalLight3D
		if sun == null:
			sun = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var wetness := 0.95 if _weather == 2 else (0.78 if _weather == 1 else 0.0)
	var sun_dir := (-sun.basis.z).normalized() if sun != null else Vector3(-0.45, -0.55, -0.68)
	var sun_col := sun.light_color if sun != null else Color(1.0, 0.88, 0.68)
	var stack: Array[Node] = []
	stack.append_array(roots)
	var seen_mats := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var mats: Array[Material] = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.mesh.surface_get_material(s)
				if sm != null:
					mats.append(sm)
		for m in mats:
			if not (m is ShaderMaterial):
				continue
			var sh_mat := m as ShaderMaterial
			var mid := sh_mat.get_instance_id()
			if seen_mats.has(mid) or sh_mat.shader == null:
				continue
			seen_mats[mid] = true
			var sp := sh_mat.shader.resource_path
			if sp.ends_with("terrain_pbr.gdshader") \
					or sp.ends_with("terrain_pbr_lite.gdshader"):
				sh_mat.set_shader_parameter("rain_wetness", wetness)
			elif sp.ends_with("water.gdshader"):
				sh_mat.set_shader_parameter("sun_direction", sun_dir)
				sh_mat.set_shader_parameter("sun_color", sun_col)
			elif sp.ends_with("promzona_river_water.gdshader"):
				sh_mat.set_shader_parameter("sun_direction", sun_dir)
				sh_mat.set_shader_parameter("sun_color", sun_col)
				sh_mat.set_shader_parameter("rain_wetness", wetness)
			elif sp.ends_with("promzona_industrial_slab.gdshader"):
				sh_mat.set_shader_parameter("rain_wetness", wetness)
			elif sp.ends_with("promzona_ground_mist.gdshader"):
				sh_mat.set_shader_parameter("sun_dir", -sun_dir)


## Called by QualityManager after any preset change (including mid-flight):
## re-apply the map's atmosphere on top of the global profile.
func on_quality_applied() -> void:
	_tune_map_environment()
	if _weather != 0:
		_apply_weather()


# --------------------------------------------------------------- prop builders
## Original valley content, unchanged.  Kept separate from _ready so the four
## frontline maps can swap in their own terrain without touching this code.
func _build_valley_props() -> void:
	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			ValleySceneBuilderScript.build_valley_mountains(self, _ground_y, 195.0, 820.0)
			ValleySceneBuilderScript.build_industrial_complex(self, Vector3(0.0, _ground_y, -28.0))
			_spawn_vegetation(300, 45.0, 510.0, 0.30)
			var d_inst := get_node_or_null("Drone") as Drone
			_flight_school = FlightSchool.new()
			add_child(_flight_school)
			_flight_school.initialize(self, d_inst, _ground_y)
		Global.PlayMode.TRAINING:
			ValleySceneBuilderScript.build_valley_mountains(self, _ground_y, 195.0, 620.0)
			ValleySceneBuilderScript.build_industrial_complex(self, Vector3(0.0, _ground_y, -28.0))
			ValleySceneBuilderScript.build_construction_crane(self, Vector3(56.0, _ground_y, -24.0), deg_to_rad(35.0))
			ValleySceneBuilderScript.build_concrete_pipe_park(self, Vector3(-58.0, _ground_y, 16.0), deg_to_rad(15.0))
			ValleySceneBuilderScript.build_container_freestyle_park(self, Vector3(22.0, _ground_y, 42.0), deg_to_rad(-10.0))
			_spawn_vegetation(410, 45.0, 175.0, 0.32)
			# Let vegetation and prop colliders enter the physics broadphase before
			# the ring course searches for clear airspace.  Combat training uses
			# one dedicated tank instead of the freestyle ring course.
			if Global.combat_training:
				var d_ct := get_node_or_null("Drone") as Drone
				_combat_training = CombatTrainingScript.new()
				add_child(_combat_training)
				_combat_training.initialize(self, d_ct, _ground_y)
			else:
				if not _defer_training_rings:
					_queue_training_ring_spawn()
		_:
			if OS.has_environment("DRONE_COMBAT_MISSION"):
				Global.combat_mission = clampi(int(OS.get_environment("DRONE_COMBAT_MISSION")), 1, 20)
			ValleySceneBuilderScript.build_valley_mountains(self, _ground_y, 195.0, 640.0)
			ValleySceneBuilderScript.build_industrial_complex(self, Vector3(0.0, _ground_y, -55.0))
			ValleySceneBuilderScript.build_combat_fortifications(self, Vector3(-40.0, _ground_y, -80.0), deg_to_rad(10.0))
			ValleySceneBuilderScript.build_construction_crane(self, Vector3(64.0, _ground_y, -95.0), deg_to_rad(45.0))
			ValleySceneBuilderScript.build_container_freestyle_park(self, Vector3(45.0, _ground_y, -60.0), deg_to_rad(25.0))
			_spawn_special_or_campaign()
			_spawn_vegetation(410, 45.0, 175.0, 0.35)
			if OS.has_environment("DRONE_RECON_VIEW"):
				call_deferred("_setup_recon_view")


## Ukrainian front-line maps.  The terrain module builds the ground, trenches,
## tree lines, craters and landmarks; this function only wires up the mission
## logic that BigLevel already owns.
func _build_frontline_props() -> void:
	var builder = load("res://scripts/util/frontline_terrain.gd")
	if builder == null:
		push_error("[BigLevel] frontline_terrain.gd missing")
		return
	builder.build(self, frontline_map, _ground_y)
	var d := get_node_or_null("Drone") as Drone
	match frontline_map:
		"steppe":
			_spawn_vegetation(450, 45.0, 165.0, 0.30)
		"village":
			_spawn_vegetation(350, 45.0, 165.0, 0.38)
		"industrial":
			_spawn_vegetation(180, 45.0, 160.0, 0.18)
		"wetlands":
			_spawn_vegetation(250, 45.0, 160.0, 0.26)
	if Global.play_mode == Global.PlayMode.COMBAT:
		_spawn_special_or_campaign()
		_start_reinforcements()
		if frontline_map == "" and not OS.has_environment("QA_NO_DESTRUCTIBLES"):
			_spawn_destructible_buildings(4, 95.0, 148.0)
	if Global.play_mode == Global.PlayMode.TRAINING:
		if Global.combat_training:
			_combat_training = CombatTrainingScript.new()
			add_child(_combat_training)
			_combat_training.initialize(self, d, _ground_y)
		elif not _defer_training_rings:
			_queue_training_ring_spawn()
	if Global.play_mode == Global.PlayMode.TUTORIAL:
		_flight_school = FlightSchool.new()
		add_child(_flight_school)
		_flight_school.initialize(self, d, _ground_y)
	var has_finalize := false
	var finalize_args := 2
	var finalize_arg0 := "level"
	for m in builder.get_script_method_list():
		if str(m.get("name", "")) == "finalize_static_batching":
			has_finalize = true
			var args: Array = m.get("args", [])
			finalize_args = args.size()
			if finalize_args >= 1:
				finalize_arg0 = str((args[0] as Dictionary).get("name", "level"))
			break
	var ft_root := get_node_or_null("FrontlineTerrain") as Node3D
	if has_finalize:
		if finalize_args <= 0:
			builder.call("finalize_static_batching")
		elif finalize_args == 1:
			builder.call("finalize_static_batching",
					ft_root if (finalize_arg0 == "root" and ft_root != null) else self)
		else:
			builder.call("finalize_static_batching",
					ft_root if (finalize_arg0 == "root" and ft_root != null) else self,
					frontline_map)
		if not OS.has_environment("QA_NO_MATERIAL_UPGRADE") \
				and (frontline_map.is_empty() or ft_root == null):
			MaterialUpgraderScript.upgrade(self, frontline_map, QualityManagerScript.get_active_level())
	if OS.has_environment("DRONE_RECON_VIEW"):
		call_deferred("_setup_recon_view")
	if OS.has_environment("DRONE_GROUND_AUDIT"):
		call_deferred("_run_ground_audit")
	if OS.has_environment("DRONE_FLOAT_AUDIT"):
		call_deferred("_run_float_audit")


## QA-only: scan every authored prop instance for a visible mesh whose lowest
## point floats above the rendered terrain.  Bridges/boats live over water by
## design and are excluded.
func _run_float_audit() -> void:
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if frontline_map.is_empty():
		print("[FLOAT] skipped: not a frontline map")
		return
	var terrain_root := get_node_or_null("FrontlineTerrain")
	if terrain_root != null and terrain_root.has_meta("qa_float_result"):
		var pre: Dictionary = terrain_root.get_meta("qa_float_result")
		print("[FLOAT] pre-batch map=", pre.get("map"),
				" checked=", int(pre.get("checked", 0)) + int(pre.get("multimesh_checked", 0)),
				" floating=", int(pre.get("floating", 0)) + int(pre.get("multimesh_floating", 0)))
		for item in pre.get("issues", []):
			print("[FLOAT] pre-batch issue ", item)
	var fassets = load("res://scripts/util/frontline_assets.gd")
	if fassets == null:
		return
	var issues := 0
	var checked := 0
	for node in get_tree().get_nodes_in_group("frontline_asset"):
		var n := node as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var nm := String(n.name).to_lower()
		if nm.contains("bridge") or nm.contains("barge") or nm.contains("boat") \
				or nm.contains("water"):
			continue
		var bb: AABB = fassets.visual_aabb(n)
		if bb.size.y < 0.05:
			continue
		checked += 1
		var p := Vector2(n.global_position.x, n.global_position.z)
		var ground := FrontlineTerrainScript.footprint_surface_height(
				frontline_map, p, bb.size.x, bb.size.z, n.global_rotation.y)
		var gap := bb.position.y - ground
		if gap > 0.65:
			issues += 1
			if issues <= 20:
				print("[FLOAT] ", n.name, " at ", n.global_position,
						" bottom=", roundf(bb.position.y * 100.0) / 100.0,
						" ground=", roundf(ground * 100.0) / 100.0,
						" gap=", roundf(gap * 100.0) / 100.0)
	print("[FLOAT] map=", frontline_map, " checked=", checked,
			" floating=", issues)
	if OS.has_environment("DRONE_FLOAT_AUDIT_QUIT"):
		get_tree().quit(0 if issues == 0 else 1)


## QA-only: after the combat layer has spawned, compare every ground vehicle
## and infantryman with the analytic terrain height.  >1.2 m difference means
## the unit is standing on a roof or another prop.
func _run_ground_audit() -> void:
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if frontline_map.is_empty():
		print("[GROUND-AUDIT] skipped: not a frontline map")
		return
	var issues := 0
	for v in _vehicles:
		if not is_instance_valid(v):
			continue
		if v.kind == Vehicle.Kind.HELI or v.kind == Vehicle.Kind.SHAHED:
			continue
		var terrain := _terrain_height_at(v.global_position.x, v.global_position.z)
		var diff := v.global_position.y - terrain
		var ok := absf(diff) < 1.2
		if not ok:
			issues += 1
		print("[GROUND-AUDIT] vehicle=%d pos=%s terrain=%.2f diff=%.2f ok=%s" % [
			v.kind, str(v.global_position), terrain, diff, str(ok)])
	for u in _infantry_units:
		if not is_instance_valid(u):
			continue
		var terrain := _terrain_height_at(u.global_position.x, u.global_position.z)
		var diff := u.global_position.y - terrain
		var ok := absf(diff) < 1.2
		if not ok:
			issues += 1
		print("[GROUND-AUDIT] infantry pos=%s terrain=%.2f diff=%.2f ok=%s" % [
			str(u.global_position), terrain, diff, str(ok)])
	print("[GROUND-AUDIT] map=", frontline_map, " issues=", issues)


## QA-only graphics audit: confirms that the whole detail stack (terrain
## nature, follow-camera grass, world dressing, 100-object kit, material
## upgrade) really exists on the loaded combat map, rather than only in code.
func _run_gfx_audit() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var ft := get_node_or_null("FrontlineTerrain")
	var mm_count := 0
	var mm_instances := 0
	var mesh_count := 0
	var pbr_meshes := 0
	var detail: Dictionary = {}
	if ft != null:
		for n in ft.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh == null:
				continue
			mm_count += 1
			mm_instances += mmi.multimesh.instance_count
			var nm := String(mmi.name).to_lower()
			for key in ["grass", "tuft", "stone", "flower", "scrub", "bush",
					"tree", "crop", "debris", "props"]:
				if nm.contains(key):
					detail[key] = int(detail.get(key, 0)) + mmi.multimesh.instance_count
					break
		for n in ft.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			mesh_count += 1
			for s in range(mi.mesh.get_surface_count()):
				var m = mi.get_surface_override_material(s)
				if m is StandardMaterial3D:
					var sm := m as StandardMaterial3D
					if sm.normal_enabled and sm.albedo_texture != null:
						pbr_meshes += 1
						break
	var fg := get_node_or_null("FollowGrass")
	var fg_count: int = (int(fg.get("count")) if fg.get("count") != null else 0) if fg != null else 0
	var fg_radius: float = (float(fg.get("radius")) if fg.get("radius") != null else 0.0) if fg != null else 0.0
	var dg_near := get_node_or_null("DenseGrassFoliage") as MultiMeshInstance3D
	var dg_far := get_node_or_null("DenseGrassFar") as MultiMeshInstance3D
	var dg_near_n := dg_near.multimesh.instance_count \
			if dg_near != null and dg_near.multimesh != null else 0
	var dg_far_n := dg_far.multimesh.instance_count \
			if dg_far != null and dg_far.multimesh != null else 0
	var wd := ft != null and bool(ft.get_meta("gfx_world_detail", false))
	var wd_factor = ft.get_meta("gfx_world_detail_factor", 0.0) if ft != null else 0.0
	var kit := int(ft.get_meta("gfx_object_kit", 0)) if ft != null else 0
	var kit_cols := int(ft.get_meta("gfx_object_kit_colliders", 0)) \
			if ft != null else 0
	var upgrades := int(ft.get_meta("gfx_material_upgrades", 0)) \
			if ft != null else 0
	var crop_fields := ft.find_children("*CropField_*", "MeshInstance3D", true,
			false).size() if ft != null else 0
	var lvl := QualityManagerScript.get_active_level()
	print("[GFX-AUDIT] map=", frontline_map, " mode=", Global.play_mode,
			" quality=", QualityManagerScript.level_name(lvl))
	print("[GFX-AUDIT] terrain: multimeshes=", mm_count,
			" instances=", mm_instances, " meshes=", mesh_count,
			" pbr_meshes=", pbr_meshes)
	print("[GFX-AUDIT] detail=", detail)
	print("[GFX-AUDIT] dressing: world_detail=", wd,
			" factor=", wd_factor, " object_kit=", kit,
			" colliders=", kit_cols, " material_upgrades=", upgrades,
			" crop_fields=", crop_fields)
	print("[GFX-AUDIT] follow_grass=", fg != null,
			" count=", fg_count, " radius=", fg_radius,
			" static_grass=", dg_near_n + dg_far_n,
			" (near=", dg_near_n, " far=", dg_far_n, ")")
	print("[GFX-AUDIT] combat: destructibles=",
			get_tree().get_nodes_in_group("destructible").size(),
			" vehicles=", get_tree().get_nodes_in_group("vehicle").size(),
			" infantry=", _infantry_units.size())


# ------------------------------------------------------------------ map load
func _map_path() -> String:
	if frontline_map != "":
		return ""
	match Global.play_mode:
		Global.PlayMode.TUTORIAL, Global.PlayMode.TRAINING:
			return "res://Assets/maps/map_training.glb"
		_:
			return "res://Assets/maps/map_combat.glb"


func _should_yield_loading() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	return tree.root.get_node_or_null("GlobalLoadingOverlay") != null \
			or OS.has_environment("DRONE_ASYNC_LOAD")


func _set_load_progress(pct: float, stage: String = "") -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	_load_progress_pct = maxf(_load_progress_pct, clampf(pct, 0.0, 100.0))
	if tree.root.get_node_or_null("GlobalLoadingOverlay") != null:
		LoadingScreen.set_progress(tree, _load_progress_pct, stage)


func _update_load_progress(pct: float, stage: String = "") -> void:
	_set_load_progress(pct, stage)


func _maybe_yield_load(pct: float = -1.0, stage: String = "", budget_ms: float = 28.0) -> void:
	if pct >= 0.0:
		_update_load_progress(pct, stage)
	if not _should_yield_loading():
		return
	var now_us := Time.get_ticks_usec()
	if _load_slice_start_us == 0:
		_load_slice_start_us = now_us
		return
	if float(now_us - _load_slice_start_us) >= budget_ms * 1000.0:
		await get_tree().process_frame
		_load_slice_start_us = Time.get_ticks_usec()


func _yield_load_frame(pct: float = -1.0, stage: String = "") -> void:
	if pct >= 0.0:
		_update_load_progress(pct, stage)
	if not _should_yield_loading():
		return
	await get_tree().process_frame
	_load_slice_start_us = Time.get_ticks_usec()


func _in_building_footprint(x: float, z: float, pad: float = 0.0) -> bool:
	if not frontline_map.is_empty():
		var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
		if not site.is_empty():
			var hc: Vector2 = site.get("center", Vector2.ZERO)
			var hh: Vector2 = site.get("half", Vector2.ZERO)
			if absf(x - hc.x) < hh.x + pad and absf(z - hc.y) < hh.y + pad:
				return true
	for zone in FrontlineTerrainScript.structure_exclusions():
		var zc: Vector2 = zone.get("center", Vector2.ZERO)
		var zh: Vector2 = zone.get("half", Vector2.ZERO)
		if absf(x - zc.x) < zh.x + pad and absf(z - zc.y) < zh.y + pad:
			return true
	return false


func _load_map_async() -> void:
	if _map_root == null:
		return
	if frontline_map == "promzona_plavni":
		MAP_FLIGHT_BOUND = 1090.0
		MAP_GROUND_SAFE = 960.0
		MAP_AIR_SAFE = 1040.0
	var path := _map_path()
	if path == "":
		var builder = load("res://scripts/util/frontline_terrain.gd")
		if builder == null:
			push_error("[BigLevel] frontline_terrain.gd missing")
		elif _should_yield_loading():
			await builder.build_terrain_async(self, frontline_map, 0.0, Callable(self, "_maybe_yield_load"))
		else:
			builder.build_terrain(self, frontline_map, 0.0)
		_prepare_bedrock_floor()
		if Global.play_mode != Global.PlayMode.TUTORIAL:
			var _prom_excl: Array = FrontlineTerrainScript.structure_exclusions()
			var _prom_site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
			var _prom_sp2: Vector2 = _prom_site.get("spawn", Vector2.ZERO)
			if _should_yield_loading():
				await FreestylePropsScript.populate_async(self, "promzona", Callable(self, "_terrain_height_at"), _prom_excl, Vector3(_prom_sp2.x, 0.0, _prom_sp2.y), 60, 52.0, 480.0, Callable(self, "_maybe_yield_load"))
			else:
				FreestylePropsScript.populate(self, "promzona", Callable(self, "_terrain_height_at"), _prom_excl, Vector3(_prom_sp2.x, 0.0, _prom_sp2.y), 60, 52.0, 480.0)
		return
	if not ResourceLoader.exists(path):
		print("[BigLevel] map not found: ", path)
		return
	var en := MenuUI.is_english()
	await _yield_load_frame(52.0,
			"LOADING MAP SCENE…" if en else "ЗАВАНТАЖЕННЯ СЦЕНИ КАРТИ…")
	# Load cleanly on main thread — avoids Godot 4.7 iOS load_threaded_request deadlocks.
	var packed: PackedScene = ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed == null:
		print("[BigLevel] map is not a scene: ", path)
		return
	await _yield_load_frame(58.0,
			"INSTANTIATING MAP SCENE…" if en else "ІНСТАНЦІЮВАННЯ СЦЕНИ КАРТИ…")
	var instance := packed.instantiate()
	_on_map_instance_before_add(instance)
	_map_root.add_child(instance)
	await _yield_load_frame(62.0)
	_apply_map_materials(instance)
	await _yield_load_frame(66.0)
	if not skip_material_upgrade and not (OS.get_name() in ["iOS", "Android"]) and not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var upgrader = load("res://scripts/util/material_upgrader.gd")
		if upgrader != null:
			await _yield_load_frame(69.0,
					"UPGRADING MAP MATERIALS…" if en else "ОНОВЛЕННЯ МАТЕРІАЛІВ…")
			upgrader.upgrade(instance, "legacy", QualityManagerScript.get_active_level())
			await _yield_load_frame(73.0)
			upgrader.apply_arch_weathering(instance, "legacy", null, 400.0, 0.0, false)
			await _yield_load_frame(76.0)
	_prepare_bedrock_floor()
	await _yield_load_frame(79.0)
	if not OS.has_environment("QA_NO_LEGACY_DETAIL"):
		await _scatter_legacy_map(instance)
		await _yield_load_frame(82.0)
	print("[BigLevel] loaded async ", path, " (mode ", Global.play_mode, ")")


func _load_map() -> void:
	if _map_root == null:
		return
	if frontline_map == "promzona_plavni":
		# Expanded 3x Promzona/Plavni battlefield (2304x2304 m).
		MAP_FLIGHT_BOUND = 1090.0
		MAP_GROUND_SAFE = 960.0
		MAP_AIR_SAFE = 1040.0
	var path := _map_path()
	if path == "":
		# Frontline maps build their own procedural clipmap terrain.  This has
		# to happen before _place_drone_over_ground() probes the surface.
		var builder = load("res://scripts/util/frontline_terrain.gd")
		if builder == null:
			push_error("[BigLevel] frontline_terrain.gd missing")
		else:
			builder.build_terrain(self, frontline_map, 0.0)
		_prepare_bedrock_floor()
		return
	if not ResourceLoader.exists(path):
		print("[BigLevel] map not found: ", path)
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print("[BigLevel] map is not a scene: ", path)
		return
	var instance := packed.instantiate()
	_map_root.add_child(instance)
	_apply_map_materials(instance)
	# Legacy GLB maps (city / valley) get the same map-wide material upgrade
	# as the handmade frontline maps, so their flat placeholder materials pick
	# up PBR normals, roughness and close-range detail automatically.
	if not skip_material_upgrade and not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var upgrader = load("res://scripts/util/material_upgrader.gd")
		if upgrader != null:
			upgrader.upgrade(instance, "legacy", QualityManagerScript.get_active_level())
			upgrader.apply_arch_weathering(instance, "legacy", null, 400.0, 0.0, false)
	if not OS.has_environment("QA_NO_LEGACY_DETAIL"):
		call_deferred("_scatter_legacy_map", instance)
	_prepare_bedrock_floor()
	print("[BigLevel] loaded ", path, " (mode ", Global.play_mode, ")")


## Legacy maps do not have the procedural FrontlineTerrain height field, so
## their clutter is placed with physics raycasts once the world is live.
func _scatter_legacy_map(instance: Node3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(instance):
		return
	var ld = load("res://scripts/util/legacy_detail.gd")
	if ld != null:
		ld.scatter(self, instance, QualityManagerScript.get_active_level())


## Bedrock safety floor placed deep in the abyss (-50m) so it NEVER interferes
## with the real terrain surface or prevents landing on grass in lower valleys.
func _prepare_bedrock_floor() -> void:
	var ground_node := get_node_or_null("Ground") as StaticBody3D
	if ground_node == null:
		return
	ground_node.collision_layer = 1
	ground_node.collision_mask = 1
	ground_node.global_position = Vector3(0.0, -50.0, 0.0)
	var fallback_ground := ground_node.get_node_or_null("MeshInstance3D") as VisualInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var fallback_col := ground_node.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if fallback_col != null:
		fallback_col.disabled = false
		fallback_col.position = Vector3.ZERO
		var box := BoxShape3D.new()
		box.size = Vector3(12000.0, 10.0, 12000.0)
		fallback_col.shape = box


func _make_tex_material(albedo_path: String, normal_path: String,
		uv_scale: float, tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	if ResourceLoader.exists(albedo_path):
		material.albedo_texture = load(albedo_path)
	if ResourceLoader.exists(normal_path):
		material.normal_enabled = true
		material.normal_texture = load(normal_path)
	material.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	material.uv1_world_triplanar = true
	material.roughness = 0.95
	material.albedo_color = tint
	return material


func _apply_map_materials(node: Node) -> void:
	var biome := _biome()
	var ground_mat: Material = null
	if ResourceLoader.exists("res://Assets/GroundMaterial.tres"):
		ground_mat = load("res://Assets/GroundMaterial.tres") as Material
	if ground_mat == null:
		ground_mat = _make_tex_material("res://Assets/textures/1.png",
				"res://Assets/textures/NormalMap.png", 0.10, biome["ground"])
	var rock := _make_tex_material("res://Assets/textures/2.png",
			"res://Assets/textures/NormalMap-2.png", 0.18, biome["rock"])
	var built := _make_tex_material("res://Assets/textures/4.png",
			"res://Assets/textures/NormalMap-1.png", 0.30, biome["built"])
	_assign_materials(node, ground_mat, rock, built)


func _assign_materials(node: Node, ground_mat: Material, rock: StandardMaterial3D,
		built: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		var name_lower := String(mesh.name).to_lower()
		var is_ground := name_lower.contains("ground") or name_lower.contains("floor") \
				or name_lower.contains("field") or name_lower.contains("terrain") \
				or name_lower.contains("trench")
		if is_ground:
			mesh.material_override = ground_mat
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			# Remove old procedural placeholder cubes/dunes/watchtowers/pads from map_*.glb
			# so only the terrain surface and ValleySceneBuilder landmarks remain.
			mesh.visible = false
			_disable_collisions_recursive(mesh)
			_disable_legacy_body_collisions(mesh)
			mesh.queue_free()
			return
	for child in node.get_children():
		_assign_materials(child, ground_mat, rock, built)


func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	for child in node.get_children():
		_disable_collisions_recursive(child)


## Imported map_*.glb assets often pair a placeholder mesh with a StaticBody3D
## that is a sibling or the parent rather than a child.  Hiding the mesh alone
## left an invisible collision box in the world, so disable those bodies too.
func _disable_legacy_body_collisions(mesh: Node) -> void:
	var parent := mesh.get_parent()
	if parent == null:
		return
	var stem := String(mesh.name).to_lower()
	if parent is CollisionObject3D and String(parent.name).to_lower().contains(stem):
		_disable_collisions_recursive(parent)
		return
	for sibling in parent.get_children():
		if sibling == mesh or not (sibling is CollisionObject3D):
			continue
		var sn := String(sibling.name).to_lower()
		if sn == stem or sn.begins_with(stem + "_") or sn.begins_with(stem + "-"):
			_disable_collisions_recursive(sibling)


var _perf_ground_cache: Dictionary = {}
var _perf_ground_cache_map := ""
var _perf_ground_ray_q: PhysicsRayQueryParameters3D = null
var _perf_drone_ref: Drone = null
var _perf_radio_ref: Node = null


func _get_perf_drone() -> Drone:
	if _perf_drone_ref == null or not is_instance_valid(_perf_drone_ref):
		_perf_drone_ref = get_node_or_null("Drone") as Drone
	return _perf_drone_ref


func _get_perf_radio() -> Node:
	if _perf_radio_ref == null or not is_instance_valid(_perf_radio_ref):
		_perf_radio_ref = get_node_or_null("RadioController")
	return _perf_radio_ref


func _find_ground_y(x: float, z: float) -> float:
	# Inside a hero hall a downward ray hits the roof, which is correct for the
	# building but wrong for every gameplay object placed on its floor.  Use the
	# authored finished-floor height instead.
	var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
	if not site.is_empty():
		var c: Vector2 = site["center"]
		var half: Vector2 = site["half"]
		if absf(x - c.x) < half.x - 3.0 and absf(z - c.y) < half.y - 3.0:
			var sink := float(site.get("sink", 0.0))
			return FrontlineTerrainScript.height_at(frontline_map, x, z) + 0.02 - sink
	# On the procedural maps the terrain height field is authoritative.  A
	# high downward ray used to hit warehouse roofs, spawning targets,
	# vehicles and infantry on rooftops.  Only legacy maps need a physics
	# probe here.
	if not frontline_map.is_empty() and not _is_authored_glb_map():
		return FrontlineTerrainScript.height_at(frontline_map, x, z) + 0.02
	if _perf_ground_cache_map != frontline_map:
		_perf_ground_cache.clear()
		_perf_ground_cache_map = frontline_map
	var cell := Vector2i(int(round(x * 0.5)), int(round(z * 0.5)))
	if _perf_ground_cache.has(cell):
		return float(_perf_ground_cache[cell])
	var space := get_world_3d().direct_space_state
	if _perf_ground_ray_q == null:
		_perf_ground_ray_q = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
		_perf_ground_ray_q.collision_mask = 1
	_perf_ground_ray_q.from = Vector3(x, 400.0, z)
	_perf_ground_ray_q.to = Vector3(x, -200.0, z)
	var drone := _get_perf_drone()
	if drone is CollisionObject3D:
		_perf_ground_ray_q.exclude = [(drone as CollisionObject3D).get_rid()]
	else:
		_perf_ground_ray_q.exclude = []
	var hit := space.intersect_ray(_perf_ground_ray_q)
	var y_hit := 0.0 if hit.is_empty() else (hit["position"] as Vector3).y
	_perf_ground_cache[cell] = y_hit
	return y_hit


func _is_authored_glb_map() -> bool:
	return frontline_map == "lis_forest_freestyle" \
			or frontline_map == "oilrig" \
			or frontline_map == "airport" \
			or frontline_map == "ruins"


func _terrain_height_at(x: float, z: float) -> float:
	if frontline_map.is_empty():
		return _ground_y
	if _is_authored_glb_map():
		return _find_ground_y(x, z)
	return FrontlineTerrainScript.height_at(frontline_map, x, z)


## Water surface for the current frontline map (very low on non-frontline maps).
func _map_water_level() -> float:
	if frontline_map.is_empty():
		return -1000.0
	return float(FrontlineTerrainScript.water_level(frontline_map))


func _is_ground_spot_clear(x: float, z: float) -> bool:
	if absf(x) > MAP_GROUND_SAFE or absf(z) > MAP_GROUND_SAFE:
		return false
	if not frontline_map.is_empty():
		var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
		if not site.is_empty():
			var hc: Vector2 = site["center"]
			var hh: Vector2 = site["half"]
			if absf(x - hc.x) < hh.x + 6.0 and absf(z - hc.y) < hh.y + 6.0:
				return false
		var ao_list: Array = FrontlineTerrainScript.STRUCT_AO_CIRCLES.get(frontline_map, [])
		var p2 := Vector2(x, z)
		for sc in ao_list:
			var sc3: Vector3 = sc
			if p2.distance_to(Vector2(sc3.x, sc3.y)) < sc3.z + 2.0:
				return false
		var h := _terrain_height_at(x, z)
		if frontline_map == "promzona_plavni":
			var canal_z := 10.0 + 12.0 * sin(x * 0.012)
			var on_span := (absf(x + 110.0) < 10.5 or absf(x - 110.0) < 10.5) \
					and absf(z - canal_z) < 24.0
			if on_span:
				return true
			return h >= _map_water_level() + 0.42
		if frontline_map == "industrial":
			var on_bridge := absf(x) < 16.0
			var riv_z := -170.0 + 10.0 * sin(x * 0.015)
			if not on_bridge and absf(z - riv_z) < 16.0 and h < -1.7:
				return false
		var wl := _map_water_level()
		if wl > -100.0:
			var pad := 0.42 if frontline_map == "wetlands" else 0.9
			if h < wl + pad:
				return false
	return true


func _find_dry_spot(x: float, z: float) -> Vector2:
	if frontline_map.is_empty():
		return Vector2(clampf(x, -148.0, 148.0), clampf(z, -148.0, 148.0))
	if _is_ground_spot_clear(x, z):
		return Vector2(x, z)
	for ring in range(1, 15):
		var radius := 10.0 * float(ring)
		for i in range(12):
			var a := TAU * float(i) / 12.0 + float(ring) * 0.35
			var px := x + cos(a) * radius
			var pz := z + sin(a) * radius
			if _is_ground_spot_clear(px, pz):
				return Vector2(px, pz)
	var best := Vector2(clampf(x, -148.0, 148.0), clampf(z, -148.0, 148.0))
	var scan_limit := 136
	if frontline_map == "promzona_plavni":
		scan_limit = int(MAP_GROUND_SAFE) - 12
		best = Vector2(clampf(x, -float(scan_limit), float(scan_limit)),
				clampf(z, -float(scan_limit), float(scan_limit)))
	var best_d2 := 1.0e12
	var orig := Vector2(x, z)
	for gx in range(-scan_limit, scan_limit + 1, 24):
		for gz in range(-scan_limit, scan_limit + 1, 24):
			if _is_ground_spot_clear(float(gx), float(gz)):
				var cand := Vector2(float(gx), float(gz))
				var d2 := cand.distance_squared_to(orig)
				if d2 < best_d2:
					best_d2 = d2
					best = cand
	return best


func _sanitize_ground_waypoints(wps: Array, closed_loop: bool = true) -> Array:
	if wps.is_empty() or frontline_map.is_empty():
		return wps
	if frontline_map in ["ruins", "airport"]:
		var seed_pts: Array = []
		for wp in wps:
			var v: Vector3 = wp as Vector3
			var dry := _find_dry_spot(v.x, v.z)
			seed_pts.append(Vector3(dry.x, _find_ground_y(dry.x, dry.y), dry.y))
		var planned := GroundRoutePlanner.plan_polyline(self, seed_pts, 5.6, MAP_GROUND_SAFE - 14.0, closed_loop)
		if planned.size() >= 2:
			var res: Array = []
			for p in planned:
				res.append(p)
			return res
		return seed_pts
	var cleaned: Array = []
	for wp in wps:
		var v: Vector3 = wp as Vector3
		var dry := _find_dry_spot(v.x, v.z)
		cleaned.append(Vector3(dry.x, v.y, dry.y))
	var out: Array = []
	var count := cleaned.size()
	var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
	for i in range(count):
		var a: Vector3 = cleaned[i]
		out.append(a)
		if i == count - 1 and not closed_loop:
			continue
		var b: Vector3 = cleaned[(i + 1) % count]
		var seg_len := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		if seg_len < 6.0:
			continue
		if frontline_map == "village":
			var riv_a := -140.0 + 18.0 * sin(a.z * 0.011)
			var riv_b := -140.0 + 18.0 * sin(b.z * 0.011)
			var a_west := a.x < riv_a - 8.0
			var b_west := b.x < riv_b - 8.0
			if a_west != b_west:
				var bridge_z := 40.0 if absf((a.z + b.z) * 0.5 - 40.0) <= absf((a.z + b.z) * 0.5 - 140.0) else 140.0
				var bx := -140.0 + 18.0 * sin(bridge_z * 0.011)
				var enter_x := bx - 22.0 if a_west else bx + 22.0
				var exit_x := bx + 22.0 if a_west else bx - 22.0
				out.append(Vector3(clampf(enter_x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE), 0.0, bridge_z))
				out.append(Vector3(clampf(bx, -MAP_GROUND_SAFE, MAP_GROUND_SAFE), 0.0, bridge_z))
				out.append(Vector3(clampf(exit_x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE), 0.0, bridge_z))
				continue
		if not site.is_empty():
			var hc: Vector2 = site["center"]
			var hh: Vector2 = site["half"]
			var steps := maxi(2, int(ceil(seg_len / 12.0)))
			var hit_hall := false
			for s_i in range(1, steps):
				var t := float(s_i) / float(steps)
				var sx := lerpf(a.x, b.x, t)
				var sz := lerpf(a.z, b.z, t)
				if absf(sx - hc.x) < hh.x + 5.0 and absf(sz - hc.y) < hh.y + 5.0:
					hit_hall = true
					break
			if hit_hall:
				var mid := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
				var cands := [
					Vector2(hc.x - hh.x - 10.0, hc.y - hh.y - 10.0),
					Vector2(hc.x - hh.x - 10.0, hc.y + hh.y + 10.0),
					Vector2(hc.x + hh.x + 10.0, hc.y - hh.y - 10.0),
					Vector2(hc.x + hh.x + 10.0, hc.y + hh.y + 10.0),
				]
				var best_c: Vector2 = cands[0]
				var best_score := 1.0e9
				for c in cands:
					var cv: Vector2 = c
					if not _is_ground_spot_clear(cv.x, cv.y):
						continue
					var sc := Vector2(a.x, a.z).distance_to(cv) + cv.distance_to(Vector2(b.x, b.z)) + cv.distance_to(mid) * 0.2
					if sc < best_score:
						best_score = sc
						best_c = cv
				if best_score < 1.0e8:
					out.append(Vector3(best_c.x, 0.0, best_c.y))
		# Also route segments around secondary structures and reserved obstacle circles.
		var cur_a: Vector3 = out[out.size() - 1]
		var struct_circles: Array = FrontlineTerrainScript.STRUCT_AO_CIRCLES.get(frontline_map, []).duplicate()
		for r_entry in FrontlineTerrainScript.get_reserved_areas():
			var rc: Vector2 = r_entry.get("pos", Vector2.ZERO)
			var rr := float(r_entry.get("radius", 0.0))
			if rr > 4.0:
				struct_circles.append(Vector3(rc.x, rc.y, rr))
		for sc_item in struct_circles:
			var sc_v: Vector3 = sc_item
			var c_xz := Vector2(sc_v.x, sc_v.y)
			var rad := sc_v.z + 5.5
			var seg_ab := Vector2(b.x - cur_a.x, b.z - cur_a.z)
			var seg_l2 := seg_ab.length_squared()
			if seg_l2 < 1.0:
				continue
			var proj_t := clampf((c_xz - Vector2(cur_a.x, cur_a.z)).dot(seg_ab) / seg_l2, 0.05, 0.95)
			var closest := Vector2(cur_a.x, cur_a.z) + seg_ab * proj_t
			if closest.distance_to(c_xz) < rad:
				if frontline_map == "promzona_plavni":
					var canal_z := 10.0 + 12.0 * sin(closest.x * 0.012)
					var on_bridge := (absf(closest.x + 110.0) < 10.5 \
							or absf(closest.x - 110.0) < 10.5) \
							and absf(closest.y - canal_z) < 25.0
					if on_bridge:
						continue
				var perp := Vector2(-seg_ab.y, seg_ab.x).normalized()
				var side1 := c_xz + perp * (rad + 4.0)
				var side2 := c_xz - perp * (rad + 4.0)
				var detour := side1 if _is_ground_spot_clear(side1.x, side1.y) and side1.distance_to(closest) <= side2.distance_to(closest) else side2
				if _is_ground_spot_clear(detour.x, detour.y):
					out.append(Vector3(detour.x, 0.0, detour.y))
					cur_a = out[out.size() - 1]
	var dedup: Array = []
	for p in out:
		var pv: Vector3 = p as Vector3
		if dedup.is_empty():
			dedup.append(pv)
		else:
			var prev: Vector3 = dedup[dedup.size() - 1]
			if Vector2(prev.x, prev.z).distance_to(Vector2(pv.x, pv.z)) >= 6.0:
				dedup.append(pv)
	return dedup if not dedup.is_empty() else cleaned


## Combat launch point: 105-148 m from the mission centroid on dry open ground
## inside the compact frontline arena.
func _pick_combat_spawn() -> Vector2:
	var centre := Vector2(_mission_offset.x, 45.0 + _mission_offset.z)
	var water := _map_water_level()
	var base_angle := PI * 0.5
	for _attempt in range(64):
		var angle := base_angle + randf_range(-0.35, 0.35)
		var radius := randf_range(95.0, 142.0)
		var p := centre + Vector2(cos(angle), sin(angle)) * radius
		if absf(p.x) > MAP_GROUND_SAFE or absf(p.y) > MAP_GROUND_SAFE:
			continue
		var h := _terrain_height_at(p.x, p.y)
		if h < water + 1.2:
			continue
		var phys := _find_ground_y(p.x, p.y)
		if absf(phys - h) > 2.2:
			continue
		return p
	return _find_dry_spot(0.0, 142.0)


var _spawn_inside_hall := false

## Safe spawn clearance from the terrain surface.  Keeps a quad/fixed-wing
## airframe high enough that its landing skids never start inside the clipmap,
## while still reading as "parked on the apron".
const SPAWN_SAFE_OFFSET := 0.50
const SPAWN_CLEAR_RADIUS := 0.62


## Physics ground probe for the spawn point.  A downward ray against layer 1
## finds the actual StaticBody3D surface (terrain, hall slab, pier); the
## analytic clipmap height is used as a sanity envelope so a roof or a stacked
## wreck directly overhead cannot be mistaken for the ground.
func _spawn_ground_height(x: float, z: float) -> float:
	var surface := 0.0
	if not frontline_map.is_empty() and not _is_authored_glb_map():
		surface = maxf(FrontlineTerrainScript.height_at(frontline_map, x, z),
				FrontlineTerrainScript.mesh_surface_height(frontline_map, x, z))
	else:
		surface = _find_ground_y(x, z)
	var space := get_world_3d().direct_space_state
	if space == null:
		return surface
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, surface + 90.0, z), Vector3(x, surface - 40.0, z))
	query.collision_mask = 1
	var drone := get_node_or_null("Drone") as CollisionObject3D
	var exclusions: Array[RID] = []
	if drone != null:
		exclusions.append(drone.get_rid())
	# On a respawn the previous launch cradle is still in the tree; do not
	# treat its top as rising terrain (that would step the spawn up each time).
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		exclusions.append(_launch_barrel.get_rid())
	query.exclude = exclusions
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var hy: float = (hit["position"] as Vector3).y
		# Authored GLB maps carry their own collidable apron/bridge slabs, whose
		# height can differ from the analytic surface by more than a metre, so
		# any layer-1 hit is authoritative there.  On procedural maps keep the
		# sanity envelope: a hall roof 20 m up or a tree trunk is not ground,
		# while bridge/apron slabs within the band are.
		if _is_authored_glb_map():
			surface = hy
		elif hy >= surface - 1.5 and hy <= surface + 2.5:
			surface = hy
	return surface


## True when a drone-sized capsule at (x, z, ground + safe offset) intersects
## any static collider (building, fence, tree trunk, vehicle wreck, ...).
func _spawn_overlaps_geometry(x: float, z: float, ground: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = SPAWN_CLEAR_RADIUS
	capsule.height = 1.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.collide_with_areas = false
	var exclusions: Array[RID] = []
	var drone := get_node_or_null("Drone") as CollisionObject3D
	if drone != null:
		exclusions.append(drone.get_rid())
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		exclusions.append(_launch_barrel.get_rid())
	query.exclude = exclusions
	# Capsule spans roughly 0.25-1.6 m above the surface, covering the skids
	# and airframe without touching flat ground under the spawn.
	query.transform = Transform3D(Basis.IDENTITY,
			Vector3(x, ground + SPAWN_SAFE_OFFSET + 0.40, z))
	var hits := space.intersect_shape(query, 4)
	if not hits.is_empty() and OS.has_environment("DRONE_SPAWN_DEBUG"):
		var first: Dictionary = hits[0]
		var collider = first.get("collider")
		print("[SPAWN] blocked at ", Vector2(x, z), " y=", ground,
				" by ", collider.name if collider is Node else str(collider))
	return not hits.is_empty()


## True only where the water mesh actually covers the ground.  The village
## water is a 60 m ribbon around the carved channel, not a global sea plane:
## using water_level() as a world-wide height wrongly rejected the dry hall
## apron (which sits only ~0.6 m above the river surface).
func _spawn_is_wet(x: float, z: float, ground: float) -> bool:
	# Promzona/Plavni: the canal is the only deep water, and both authored
	# bridge decks are dry ground even though the analytic terrain below them
	# is the canal bed.
	if frontline_map == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var on_bridge := (absf(x + 110.0) < 10.5 or absf(x - 110.0) < 10.5) \
				and absf(z - canal_z) < 24.0
		if on_bridge:
			return false
		var canal_wl := _map_water_level()
		return canal_wl > -100.0 and ground < canal_wl + 0.42
	# The forest river is authored in the terrain GLB, not in the analytic
	# frontline height field, so check it before the generic water guard.
	if frontline_map == "lis_forest_freestyle":
		return FrontlineTerrainScript.forest_is_water(x, z, ground)
	var water := _map_water_level()
	if water < -900.0 or ground >= water + 0.30:
		return false
	match frontline_map:
		"village":
			var river_x := -170.0 + 35.0 * sin(z * 0.008)
			return absf(x - river_x) < 36.0
		"wetlands":
			return true
		_:
			return false


func _spawn_candidate(x: float, z: float) -> Dictionary:
	var ground := _spawn_ground_height(x, z)
	var valid := not _spawn_is_wet(x, z, ground)
	if valid:
		valid = not _spawn_overlaps_geometry(x, z, ground)
	return {"pos": Vector2(x, z), "ground": ground, "valid": valid}


## Spiral search over a 3-30 m grid until a dry, collision-free cell is found.
## The selected point is always re-probed against physics, never trusted from
## the analytic height alone.
func _resolve_spawn_position(origin: Vector2) -> Dictionary:
	var best := _spawn_candidate(origin.x, origin.y)
	if best["valid"]:
		return best
	var fallback := best
	for ring in range(1, 11):
		var radius := 3.0 * float(ring)
		for i in range(16):
			var angle := TAU * float(i) / 16.0 + float(ring) * 0.37
			var px := origin.x + cos(angle) * radius
			var pz := origin.y + sin(angle) * radius
			if absf(px) > MAP_GROUND_SAFE or absf(pz) > MAP_GROUND_SAFE:
				continue
			var candidate := _spawn_candidate(px, pz)
			if candidate["valid"]:
				if OS.has_environment("DRONE_SPAWN_DEBUG"):
					print("[SPAWN] nudged from ", origin, " to ",
							candidate["pos"], " radius=", radius)
				return candidate
			# Keep the highest dry candidate as a graceful fallback if every
			# scanned cell is crowded.
			if candidate["ground"] > float(fallback["ground"]):
				fallback = candidate
	return fallback


func _place_drone_over_ground() -> void:
	var d := get_node_or_null("Drone") as Drone
	var respawn := get_node_or_null("Respawn") as Node3D
	if d == null or respawn == null:
		return
	_spawn_inside_hall = false
	if Global.play_mode == Global.PlayMode.TUTORIAL:
		# Flight-school strip centered inside the compact arena bounds.
		var tut_origin := Vector2(-48.0, 138.0)
		if frontline_map == "promzona_plavni":
			# Straight down the flat dry training strip at X = -225.
			tut_origin = Vector2(-225.0, 145.0)
		var tut_spawn := _find_dry_spot(tut_origin.x, tut_origin.y)
		respawn.global_position = Vector3(tut_spawn.x, respawn.global_position.y,
				tut_spawn.y)
		respawn.rotation = Vector3.ZERO
	elif Global.play_mode == Global.PlayMode.TRAINING:
		if Global.combat_training:
			# Combat training reuses the clear north-field strip of the village
			# map, so the tank always sits on open, obstacle-free ground.
			var ct_origin := Vector2(-48.0, 138.0)
			if frontline_map == "promzona_plavni":
				ct_origin = Vector2(-225.0, 145.0)
			var ct_spawn := _find_dry_spot(ct_origin.x, ct_origin.y)
			respawn.global_position = Vector3(ct_spawn.x, respawn.global_position.y,
					ct_spawn.y)
			respawn.rotation = Vector3.ZERO
		elif OS.has_environment("DRONE_WINDOW_DEMO"):
			# Right in front of CentralFactoryWing 1st floor window (Z=-38.9 facade)
			respawn.global_position = Vector3(2.6, respawn.global_position.y, -34.2)
			respawn.rotation = Vector3(deg_to_rad(-5.0), deg_to_rad(8.0), 0.0)
		elif OS.has_environment("DRONE_CRANE_DEMO"):
			# High vantage point overlooking the 44m yellow crane and stunt complex
			respawn.global_position = Vector3(16.0, respawn.global_position.y, 18.0)
			respawn.rotation = Vector3(deg_to_rad(-8.0), deg_to_rad(-43.0), 0.0)
		elif frontline_map == "promzona_plavni":
			# Freestyle launch on the southern dike, aimed straight at Ring 1.
			respawn.global_position = Vector3(-110.0, respawn.global_position.y, 235.0)
			respawn.rotation = Vector3.ZERO
		elif frontline_map != "" and not FrontlineTerrainScript.HALL_SITES.get(frontline_map, {}).is_empty():
			# Start on the apron OUTSIDE the hero hall.  The old interior spawn
			# put the drone on the hall floor/road and the first view was often
			# inside a texture; the east apron gives a clear take-off and the
			# hall is still right behind the operator.
			var site: Dictionary = FrontlineTerrainScript.HALL_SITES[frontline_map]
			var c: Vector2 = site["center"]
			var half: Vector2 = site["half"]
			var spawn: Vector2 = site.get("spawn", Vector2(c.x, c.y + half.y + 26.0))
			var syaw: float = float(site.get("spawn_yaw", PI))
			if Global != null and bool(Global.menu_settings.get("flank_spawn", false)):
				spawn = _find_dry_spot(clampf(spawn.x - 52.0, -142.0, 142.0), clampf(spawn.y - 12.0, -142.0, 142.0))
				syaw = atan2(spawn.x, spawn.y)
			_spawn_inside_hall = false
			respawn.global_position = Vector3(spawn.x, respawn.global_position.y, spawn.y)
			respawn.rotation = Vector3(0.0, syaw, 0.0)
		elif frontline_map != "":
			respawn.global_position = Vector3(-16.0, respawn.global_position.y, 44.0)
			respawn.rotation = Vector3(0.0, deg_to_rad(-8.0), 0.0)
		else:
			# Launch position overlooking the freight train and industrial factory complex.
			respawn.global_position = Vector3(-16.0, respawn.global_position.y, 44.0)
			respawn.rotation = Vector3(0.0, deg_to_rad(-8.0), 0.0)
	else:
		# COMBAT mode: keep the operator inside the hero hall where possible.
		# The mission targets still live around the map's objective centroid, so
		# the first move is: arm, climb through the skylight or fly out of the
		# door, then search for the target block.
		var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
		if frontline_map == "promzona_plavni":
			# Southern Launch Plateau: overlooks Plavni canals, both bridges
			# and the North Promzona industrial yard.
			respawn.global_position = Vector3(0.0, respawn.global_position.y, 275.0)
			respawn.rotation = Vector3.ZERO
		elif not site.is_empty():
			var c: Vector2 = site["center"]
			var half: Vector2 = site["half"]
			var spawn: Vector2 = site.get("spawn", Vector2(c.x, c.y + half.y + 26.0))
			var syaw: float = float(site.get("spawn_yaw", PI))
			if Global != null and bool(Global.menu_settings.get("flank_spawn", false)):
				spawn = _find_dry_spot(clampf(spawn.x - 52.0, -142.0, 142.0), clampf(spawn.y - 12.0, -142.0, 142.0))
				syaw = atan2(spawn.x, spawn.y)
			_spawn_inside_hall = false
			respawn.global_position = Vector3(spawn.x, respawn.global_position.y, spawn.y)
			respawn.rotation = Vector3(0.0, syaw, 0.0)
		else:
			# Legacy valley / naval mission: launch far away from the target area.
			var spawn := _pick_combat_spawn()
			if OS.has_environment("DRONE_SPAWN_AT"):
				var parts := OS.get_environment("DRONE_SPAWN_AT").split(",")
				if parts.size() == 2:
					spawn = Vector2(float(parts[0]), float(parts[1]))
			respawn.global_position = Vector3(spawn.x, respawn.global_position.y, spawn.y)
			var to_target := Vector3(0.0, 0.0, 90.0) - Vector3(spawn.x, 0.0, spawn.y)
			respawn.rotation = Vector3(0.0, atan2(-to_target.x, -to_target.z), 0.0)
	if absf(respawn.global_position.x) > MAP_GROUND_SAFE or absf(respawn.global_position.z) > MAP_GROUND_SAFE:
		var clamped_spawn := _find_dry_spot(
				clampf(respawn.global_position.x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE),
				clampf(respawn.global_position.z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE))
		respawn.global_position.x = clamped_spawn.x
		respawn.global_position.z = clamped_spawn.y
	# The hall has a collidable roof, so a vertical raycast from 400 m would put
	# the spawn on top of it.  The authored interior spawns are the only ones
	# that use the analytic floor; every exterior spawn must pass the physics
	# ray + capsule-clearance probe.
	var water_y := _map_water_level()
	if _spawn_inside_hall:
		var hall_site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
		var hall_sink := float(hall_site.get("sink", 0.0))
		_ground_y = FrontlineTerrainScript.height_at(frontline_map,
				respawn.global_position.x, respawn.global_position.z) + 0.02 - hall_sink
	else:
		# Keep the combat launch point out of dense copses/crowns, then resolve
		# it against the actual physics surface.
		var nearby_trees := _tree_positions_snapshot()
		if not nearby_trees.is_empty():
			var clear_pt := _find_clear_spawn(Vector2(respawn.global_position.x,
					respawn.global_position.z), nearby_trees, 26.0)
			var clear_ground := _find_ground_y(clear_pt.x, clear_pt.y)
			if clear_ground >= water_y + 0.35:
				respawn.global_position.x = clear_pt.x
				respawn.global_position.z = clear_pt.y
		var resolved := _resolve_spawn_position(Vector2(
				respawn.global_position.x, respawn.global_position.z))
		var resolved_pos: Vector2 = resolved["pos"]
		respawn.global_position.x = resolved_pos.x
		respawn.global_position.z = resolved_pos.y
		_ground_y = float(resolved["ground"])
		if not bool(resolved["valid"]):
			push_warning("[BigLevel] no fully clear spawn cell found near %s; using the highest dry fallback" % str(resolved["pos"]))
		# Last-resort dry search if the entire scan fell into the river.
		if _spawn_is_wet(respawn.global_position.x, respawn.global_position.z,
				_ground_y):
			var dry := _find_dry_spot(respawn.global_position.x, respawn.global_position.z)
			var dry_candidate := _spawn_candidate(dry.x, dry.y)
			respawn.global_position.x = dry.x
			respawn.global_position.z = dry.y
			_ground_y = float(dry_candidate["ground"])
	var target := respawn.global_position
	if OS.has_environment("DRONE_WINDOW_DEMO"):
		target.y = _ground_y + 3.8
	elif OS.has_environment("DRONE_CRANE_DEMO"):
		target.y = _ground_y + 26.0
	else:
		# Park the airframe above the apron, not on top of a 0.9 m barrel.  The
		# launch stand is retained as a low cradle and the spawn uses the
		# documented 0.3-0.5 m safe offset, with skids clear of its collider.
		var barrel_top := _setup_launch_barrel(Vector3(respawn.global_position.x,
				_ground_y, respawn.global_position.z))
		# The spawn pad's collider top sits 0.16 m above the ground.  Clear it
		# by the live body half-height (+ a small margin) instead of assuming
		# the old fixed skid height.
		var half_y := 0.15
		var body_col := d.get_node_or_null("BodyCol") as CollisionShape3D
		if body_col != null and body_col.shape is BoxShape3D:
			half_y = (body_col.shape as BoxShape3D).size.y * 0.5
		target.y = maxf(_ground_y + maxf(SPAWN_SAFE_OFFSET, 0.16 + half_y + 0.04),
				_ground_y + barrel_top + half_y + 0.02)
	respawn.global_position = target
	if not _spawn_inside_hall:
		_add_spawn_pad(Vector2(target.x, target.z), _ground_y)
	d.global_transform = respawn.global_transform
	# A teleport must not be read as a hard landing on the very next step.
	d.reset_motion_history()
	_drone_prev_pos = d.global_position
	_drone_last_speed = 0.0
	_drone_peak_speed = 0.0
	if OS.has_environment("DRONE_SPAWN_DEBUG"):
		var tgt := Vector3(_mission_offset.x, 0.0, 90.0 + _mission_offset.z)
		print("[SPAWN] map=", frontline_map, " mode=", Global.play_mode,
				" pos=", target, " ground=", _ground_y, " water=", _map_water_level(),
				" dist_target=", Vector2(target.x, target.z).distance_to(Vector2(tgt.x, tgt.z)))
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	d.freeze = true
	d.flight_controller.reset()
	if not d.flight_controller.armed.is_connected(_on_drone_armed):
		d.flight_controller.connect("armed", Callable(self, "_on_drone_armed"))
	if not d.flight_controller.arm_failed.is_connected(_on_arm_failed):
		d.flight_controller.connect("arm_failed", Callable(self, "_on_arm_failed"))
	if not d.respawned.is_connected(_on_respawned):
		d.connect("respawned", Callable(self, "_on_respawned"))


var _launch_barrel: StaticBody3D = null
var _shot_busy := false


func _add_spawn_pad(p: Vector2, y: float) -> void:
	var pad := get_node_or_null("SpawnPad") as MeshInstance3D
	if pad == null:
		pad = MeshInstance3D.new()
		pad.name = "SpawnPad"
		var box := BoxMesh.new()
		box.size = Vector3(6.5, 0.04, 6.5)
		pad.mesh = box
		pad.material_override = CC0PropLibrary.make_pbr_material(
				"hangar_concrete_floor", Color(0.62, 0.61, 0.58), 0.25, 0.94, 0.0, 0.14)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pad)
	# Keep the visual pad nearly flush with the road (top at y + 0.03) while the
	# solid 1.0 m collider top sits 0.05 m higher (y + 0.08) so the low FPV
	# camera near-plane never slices through the concrete slab while resting.
	pad.position = Vector3(p.x, y + 0.01, p.y)
	var pad_col := pad.get_node_or_null("SpawnPadCol") as StaticBody3D
	if pad_col == null:
		pad_col = StaticBody3D.new()
		pad_col.name = "SpawnPadCol"
		pad_col.collision_layer = 1
		pad_col.collision_mask = 1
		var pad_shape := CollisionShape3D.new()
		var pad_box := BoxShape3D.new()
		pad_box.size = Vector3(6.5, 1.0, 6.5)
		pad_shape.shape = pad_box
		# Visual box centre is y + 0.01; -0.43 puts the 1.0 m collider top at
		# y + 0.08 (0.05 m above the visual top) and extends 0.92 m underground.
		pad_shape.position = Vector3(0.0, -0.43, 0.0)
		pad_col.add_child(pad_shape)
		pad.add_child(pad_col)


## F2: freeze the airframe for one rendered frame, grab the viewport and put
## the drone back exactly as it was.  Screenshots no longer catch a moving
## frame, and the image is saved next to the EXE (or the project in-editor).
func _capture_player_screenshot() -> void:
	if _shot_busy:
		return
	_shot_busy = true
	var d := get_node_or_null("Drone") as Drone
	var was_frozen := true
	if d != null:
		was_frozen = d.freeze
		d.freeze = true
		d.linear_velocity = Vector3.ZERO
		d.angular_velocity = Vector3.ZERO
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or not is_instance_valid(self):
		return
	var vp := get_viewport()
	if vp == null or vp.get_texture() == null:
		return
	var image := vp.get_texture().get_image()
	var base := OS.get_executable_path().get_base_dir()
	if not OS.has_feature("template"):
		base = ProjectSettings.globalize_path("res://")
	var dir := base.path_join("screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system(false, true)
	stamp = stamp.replace(":", "-").replace(" ", "_")
	var path := dir.path_join("sky_horizon_" + stamp + ".png")
	var err := image.save_png(path)
	if err != OK:
		# A read-only EXE folder (Program Files) must not lose the shot.
		dir = ProjectSettings.globalize_path("user://screenshots")
		DirAccess.make_dir_recursive_absolute(dir)
		path = dir.path_join("sky_horizon_" + stamp + ".png")
		err = image.save_png(path)
	_set_flash(_txt("СКРІНШОТ: " + ("збережено" if err == OK else "помилка " + str(err)),
			"SCREENSHOT: " + ("SAVED" if err == OK else "ERROR " + str(err))))
	print("[SHOT_USER] ", path, " err=", err)
	if d != null:
		d.freeze = was_frozen
	_shot_busy = false


## QA: exercise the F2 screenshot path without a keyboard and verify that the
## airframe is frozen for the capture and restored afterwards.
func _shot_test() -> void:
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	var before := d.global_position if d != null else Vector3.ZERO
	var was_frozen := d.freeze if d != null else true
	await _capture_player_screenshot()
	await get_tree().process_frame
	var ok := true
	if d != null:
		if d.global_position.distance_to(before) > 0.02:
			printerr("[SHOTTEST] FAIL drone moved during capture")
			ok = false
		if d.freeze != was_frozen:
			printerr("[SHOTTEST] FAIL freeze state not restored")
			ok = false
	print("[SHOTTEST] RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func _setup_launch_barrel(pos: Vector3) -> float:
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		_launch_barrel.queue_free()
		_launch_barrel = null
	
	var barrel := StaticBody3D.new()
	barrel.name = "TacticalLaunchBarrel"
	# Low cradle: the airframe now spawns at the documented 0.5 m safe offset
	# instead of balancing on a chest-high drum whose collider could snag the
	# landing skids on the first arm.  Top of the cradle is ~0.32 m, leaving a
	# clear gap below the 0.5 m body origin.
	var barrel_h: float = 0.30
	var barrel_r: float = 0.36
	barrel.position = Vector3(pos.x, pos.y + barrel_h * 0.5, pos.z)
	
	# Main drum body
	var body_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = barrel_r
	cyl.bottom_radius = barrel_r
	cyl.height = barrel_h
	body_mesh.mesh = cyl
	var b_mat := CC0PropLibrary.make_pbr_material(
			"rusty_painted_metal", Color(0.76, 0.72, 0.68), 0.45, 0.78, 0.35, 0.30)
	body_mesh.material_override = b_mat
	# Render layer 2: visible in chase/orbit cameras, hidden from the FPV
	# camera (cull_mask = layer 1) so the launch pad cannot fill the pilot view.
	body_mesh.layers = 2
	barrel.add_child(body_mesh)
	
	# Top launch mat (rubber pad with tactical crosshair)
	var pad := MeshInstance3D.new()
	var pad_cyl := CylinderMesh.new()
	pad_cyl.top_radius = barrel_r + 0.03
	pad_cyl.bottom_radius = barrel_r + 0.03
	pad_cyl.height = 0.025
	pad.mesh = pad_cyl
	pad.position = Vector3(0.0, barrel_h * 0.5 + 0.012, 0.0)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.08, 0.09, 0.08)
	pad_mat.roughness = 0.85
	pad_mat.metallic = 0.05
	pad.material_override = pad_mat
	pad.layers = 2
	barrel.add_child(pad)
	
	# Outer yellow/black hazard trim ring
	var trim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = barrel_r - 0.02
	torus.outer_radius = barrel_r + 0.03
	trim.mesh = torus
	trim.position = Vector3(0.0, barrel_h * 0.5 + 0.018, 0.0)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.80, 0.58, 0.12) # Military hazard amber
	trim_mat.roughness = 0.55
	trim_mat.metallic_specular = 0.25
	trim.material_override = trim_mat
	trim.layers = 2
	barrel.add_child(trim)
	
	# Physical collision shape
	var col := CollisionShape3D.new()
	var c_shape := CylinderShape3D.new()
	c_shape.height = barrel_h + 0.03
	c_shape.radius = barrel_r + 0.03
	col.shape = c_shape
	barrel.add_child(col)
	
	add_child(barrel)
	_launch_barrel = barrel
	return barrel_h + 0.025


func _on_drone_armed(_mode: int) -> void:
	if is_operator_launch_active():
		var d_lock := get_node_or_null("Drone") as Drone
		if d_lock != null:
			d_lock.freeze = true
			d_lock.linear_velocity = Vector3.ZERO
			d_lock.angular_velocity = Vector3.ZERO
			if d_lock.flight_controller != null and d_lock.flight_controller.state_armed:
				d_lock.flight_controller.set_armed(false)
		return
	if is_catapult_launch_active():
		var d_cat := get_node_or_null("Drone") as Drone
		if d_cat != null:
			d_cat.freeze = true
			d_cat.linear_velocity = Vector3.ZERO
			d_cat.angular_velocity = Vector3.ZERO
		if _catapult_launch != null and is_instance_valid(_catapult_launch) \
				and _catapult_launch.has_method("trigger_launch"):
			_catapult_launch.call("trigger_launch")
		return
	var d := get_node_or_null("Drone") as Drone
	if d != null:
		var in_catapult_boost := d.get("_catapult_boost_timer") != null \
				and float(d.get("_catapult_boost_timer")) > 0.0
		if not in_catapult_boost:
			# Clear velocities from the frozen spawn/reset first, so the first
			# physics step cannot interpret the teleport as a hard impact.
			d.linear_velocity = Vector3.ZERO
			d.angular_velocity = Vector3.ZERO
			d.reset_motion_history()
		# Unfreeze smoothly so throttle lifts off from the barrel without dropping
		d.freeze = false
		if d.flight_controller != null and d.flight_controller.flight_mode == FlightController.FlightMode.AUTO:
			if d.flight_controller.has_method("restore_preferred_flight_mode"):
				d.flight_controller.call("restore_preferred_flight_mode")
			elif d.flight_controller.has_method("resolve_flight_mode"):
				d.flight_controller.select_flight_mode(
						int(d.flight_controller.call("resolve_flight_mode", FlightController.FlightMode.LEVEL)))
			else:
				d.flight_controller.select_flight_mode(FlightController.FlightMode.LEVEL)
	# Once the pilot is flying, the big keyboard cheat-sheet is just clutter.
	var help := get_node_or_null("Help")
	if help is CanvasLayer:
		(help as CanvasLayer).visible = false
	if not _mission_started and not _mission_finished:
		_start_mission()


func _on_arm_failed(reason) -> void:
	var text := str(reason)
	if text == "THROTTLE_NOT_LOW" or text == "1":
		_set_flash(_txt("АРМІНГ ЗАБЛОКОВАНО: ЗНИЗЬТЕ ГАЗ ДО НУЛЯ!",
				"ARMING BLOCKED: LOWER THROTTLE TO ZERO!"))
	else:
		_set_flash(_txt("АРМІНГ НЕ ВДАВСЯ: %s", "ARMING FAILED: %s")
				% MenuUI.translate_text(text))


func _on_respawned() -> void:
	if _airframes_limited() and _sortie_airframes_left <= 0:
		return
	if _operator_launch != null and is_instance_valid(_operator_launch) \
			and (is_operator_launch_active() or (_operator_launch.has_method("is_closed") \
			and not bool(_operator_launch.call("is_closed")))):
		force_close_operator_launch(true)
	_kill_cam_triggered = false
	_kill_cam_paused_drone = false
	_pending_kamikaze_respawn = false
	_pending_airframe_fail = false
	_crash_handled_sortie = false
	_deactivate_crash_camera()
	_deactivate_bomb_drop_camera()
	_active_dropped_payloads = 0
	_pending_post_drop_rearm = false
	_airframe_consumed_this_life = false
	if _kamikaze_respawn_timer != null and is_instance_valid(_kamikaze_respawn_timer):
		_kamikaze_respawn_timer.stop()
	if _airframe_fail_timer != null and is_instance_valid(_airframe_fail_timer):
		_airframe_fail_timer.stop()
	var d_vis := get_node_or_null("Drone") as Drone
	if d_vis != null:
		d_vis.visible = true
	_place_drone_over_ground()
	_sync_fpv_drone_model(true, false, true)
	_reset_fiber_cable()
	if Global.play_mode == Global.PlayMode.TUTORIAL and _flight_school != null \
			and is_instance_valid(_flight_school) \
			and _flight_school.current_step < FlightSchool.Step.COMPLETED:
		_flight_school.reset_step()
	if Global.play_mode == Global.PlayMode.TRAINING and _combat_training != null \
			and is_instance_valid(_combat_training):
		_combat_training.on_player_respawn()
	_payload_ammo_left = int(DroneCatalog.preset(Global.drone_preset).get(
			"payload", 0))
	_reset_fpv_payload()
	_refresh_model_visibility()
	_mah = 0.0
	_rings_passed = 0
	_ring_clean_streak = 0
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		_score = 0
		_mission_time = 0.0
		_freestyle_ghost_saved_once = false
	_sync_active_training_ring(false)
	_reset_custom_training_course()
	_ghost_record_samples.clear()
	_ghost_record_timer = 0.0
	_ghost_play_timer = 0.0
	if _ghost_node != null and is_instance_valid(_ghost_node) and _ghost_node.has_method("reset_replay"):
		_ghost_node.reset_replay()
		if not _ghost_node.replay.is_empty():
			_ghost_node.start_replay()
	if not _mission_started:
		_radio_beat_01_sent = false
		_radio_beat_02_sent = false
		_radio_beat_03_sent = false
		_radio_beat_04_sent = false
	_radio_beat_02_fallback_timer = -1.0
	_radio_cooldown = 0.0
	_radio_subtitle_timer = 0.0
	_audio_duck_timer = 0.0
	if _radio_subtitle_panel != null:
		_radio_subtitle_panel.visible = false
	if Audio != null and Audio.has_method("stop_radio"):
		Audio.call("stop_radio")
	# Do not replay radio callouts on mid-mission respawn: radio chatter plays
	# only at initial mission start and at mission completion.


## R / respawn in this arcade level also re-arms, matching the on-screen
## "respawn / rearm" hint: the pilot is back in the air with one key press.
func request_respawn() -> void:
	if is_operator_launch_active():
		return
	_respawn_and_rearm()


func _respawn_and_rearm() -> void:
	if _mission_finished or _victory_scheduled or (_airframes_limited() and _sortie_airframes_left <= 0):
		return
	var vtx := get_node_or_null("VtxLoss")
	if vtx != null and is_instance_valid(vtx):
		vtx.queue_free()
	_flash_timer = 0.0
	_flash_token += 1
	if _hud_message != null and is_instance_valid(_hud_message):
		_hud_message.visible = false
		_hud_message.text = ""
	if _should_use_operator_launch():
		_clear_operator_launch()
	elif _operator_launch != null:
		force_close_operator_launch(true)
		_clear_operator_launch()
	_respawn_seq += 1
	var seq := _respawn_seq
	_crash_handled_sortie = false
	_deactivate_crash_camera()
	_water_crash_timer = 0.0
	if _training_auto_restart_timer != null and is_instance_valid(_training_auto_restart_timer):
		_training_auto_restart_timer.stop()
	if TouchControls != null and TouchControls.has_method("_reset_sticks"):
		TouchControls.call("_reset_sticks")
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	await d._on_reset()
	if seq != _respawn_seq or not is_inside_tree() or not is_instance_valid(d):
		return
	_battery = 25.2
	_low_battery_announced = false
	_payload_dropped = false
	_active_dropped_payloads = 0
	if d.has_method("refill_payload"):
		d.call("refill_payload", true)
	if has_method("_reset_fpv_payload"):
		_reset_fpv_payload()
	if has_method("_refresh_model_visibility"):
		_refresh_model_visibility()
	if _weapon_controller != null and is_instance_valid(_weapon_controller):
		if _weapon_controller.has_method("refill_ammo"):
			_weapon_controller.call("refill_ammo", true)
		else:
			_weapon_controller.call("setup", d, self)
	if not _mission_finished and not _victory_scheduled and not _pending_combat_complete \
			and _should_use_operator_launch():
		_clear_catapult()
		if _start_operator_launch():
			return
	else:
		_clear_operator_launch()
	if _should_use_catapult_launch():
		if _setup_or_reset_catapult():
			return
	else:
		_clear_catapult()
	d.freeze = false
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	# Let the teleport settle before arming; arming in the same physics frame
	# as the transform assignment can fling the body.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if seq != _respawn_seq or not is_inside_tree() or not is_instance_valid(d):
		return
	if d.flight_controller != null and not d.flight_controller.state_armed:
		d.flight_controller.request_arm(true)


func _schedule_auto_respawn(delay_sec: float = 1.25, _reason: String = "") -> void:
	if _mission_finished or _victory_scheduled or _pending_combat_complete:
		return
	_respawn_seq += 1
	var seq := _respawn_seq
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(delay_sec, false).timeout
	if seq != _respawn_seq or not is_inside_tree() or not is_instance_valid(self):
		return
	if _mission_finished or _victory_scheduled or _pending_combat_complete or tree.paused:
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_schedule_auto_respawn(0.6, _reason)
		return
	_respawn_and_rearm()


func _airframes_limited() -> bool:
	if Global.play_mode != Global.PlayMode.COMBAT:
		return false
	if OS.has_environment("DRONE_FULLTEST") or OS.has_environment("DRONE_AUTOTEST") \
			or OS.has_environment("DRONE_RETRY_TEST") or OS.has_environment("QA_NO_AIRFRAME_LIMIT"):
		return false
	return true


func _init_airframe_reserve() -> void:
	var needed := maxi(_mission_targets_total, 2)
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			_sortie_airframes_total = maxi(needed + 3, 5)
		Global.Difficulty.OPERATOR:
			_sortie_airframes_total = maxi(needed + 1, 3)
		_:
			_sortie_airframes_total = maxi(needed, 2)
	_sortie_airframes_left = _sortie_airframes_total
	_airframe_consumed_this_life = false


func consume_sortie_airframe(reason: String = "") -> bool:
	if _mission_finished or _victory_scheduled or not _airframes_limited():
		return true
	if _airframe_consumed_this_life:
		return _sortie_airframes_left > 0
	_airframe_consumed_this_life = true
	_sortie_airframes_left = maxi(_sortie_airframes_left - 1, 0)
	if _sortie_airframes_left <= 0:
		var objectives_done := _strike_objectives_done()
		if not objectives_done:
			var delay := 1.2 if reason == "STRIKE" else 1.0
			if _airframe_fail_timer == null or not is_instance_valid(_airframe_fail_timer):
				_airframe_fail_timer = Timer.new()
				_airframe_fail_timer.name = "AirframeFailTimer"
				_airframe_fail_timer.one_shot = true
				_airframe_fail_timer.timeout.connect(_resolve_airframe_exhausted)
				add_child(_airframe_fail_timer)
			_airframe_fail_timer.start(delay)
			return false
	return true


func _resolve_airframe_exhausted() -> void:
	if _mission_finished or _victory_scheduled or _pending_combat_complete:
		_pending_airframe_fail = false
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_pending_airframe_fail = true
		return
	_pending_airframe_fail = false
	if _strike_objectives_done():
		_check_combat_mission_complete()
		return
	_finish_mission(_txt(
		"ВСІ БОРТИ ВТРАЧЕНО — МІСІЮ ПРОВАЛЕНО",
		"ALL AIRFRAMES LOST — MISSION FAILED"), true)


# ------------------------------------------------------------------ mission
func _start_mission() -> void:
	_mission_started = true
	_mission_time = 0.0
	_kamikaze_wave_triggered = false
	_kamikaze_wave_count = 0
	_freestyle_ghost_saved_once = false
	_payload_drops = 0
	_payload_hits = 0
	_init_airframe_reserve()
	_radio_beat_01_sent = false
	_radio_beat_02_sent = false
	_radio_beat_03_sent = false
	_radio_beat_04_sent = false
	_radio_beat_02_fallback_timer = -1.0
	_radio_cooldown = 0.0
	_radio_subtitle_timer = 0.0
	_audio_duck_timer = 0.0
	if Audio != null and Audio.has_method("stop_radio"):
		Audio.call("stop_radio")
	_set_message("")
	_set_flash(_mission_title())
	if _ghost_node != null and is_instance_valid(_ghost_node) and not _ghost_node.replay.is_empty():
		_ghost_node.reset_replay()
		_ghost_node.start_replay()
	if Global.play_mode == Global.PlayMode.COMBAT:
		for kd in get_tree().get_nodes_in_group("enemy_kamikaze"):
			if is_instance_valid(kd) and kd.has_method("activate"):
				kd.call("activate")
		if Global.special_mission > 0:
			_play_radio_callout(
				_txt("Штаб, я Борт-01. Операція «%s» — заходжу на курс. Прийом." % Global.get_special_mission_name(Global.special_mission),
					"HQ, this is Flight-01. Operation %s underway, commencing run. Over." % Global.get_special_mission_name(Global.special_mission)),
				true, "01")
			_radio_beat_01_sent = true
			# Місія перехоплення: один чоловік (льотчик) і одна жінка (Штаб)
			# на початку. Хвилі не озвучуємо, щоб жіночий голос не повторювався.
			_radio_beat_02_fallback_timer = -1.0 if Global.special_mission == 10 else 5.0
			if Global.special_mission == 10:
				_radio_beat_02_sent = true
				_play_radio_callout(
					_txt("Борт-01, Штаб на зв'язку. Сектор перехоплення зайнято, чекаємо цілі. Завершуйте.",
						"Flight-01, HQ on frequency. Intercept sector is set, standing by for contacts. Out."),
					true, "02")
		else:
			_play_radio_callout(
				_txt("Штаб, я Борт-01. Ціль у квадраті спостерігаю, заходжу на бойовий курс. Прийом.",
					"HQ, this is Flight-01. Target spotted in sector, commencing attack run. Over."),
				true, "01")
			_radio_beat_01_sent = true
			if not _mission_phase_active:
				_setup_mission_phases()


func _setup_mission_phases() -> void:
	_mission_phase_active = true
	_mission_phase_hold = 0.0
	var respawn := get_node_or_null("Respawn") as Node3D
	var spawn := _clamp_ground_vec3(Vector3(respawn.global_position.x, 0.0, respawn.global_position.z)) \
			if respawn != null else Vector3(10.0, 0.0, 140.0)
	var recon_base := Vector3.ZERO
	match MissionCatalog.get_campaign_archetype(Global.combat_mission):
		1:
			recon_base = Vector3(-5.0, 0.0, 72.0)
		2:
			recon_base = Vector3(0.0, 0.0, 50.0)
		3:
			recon_base = Vector3(0.0, 0.0, 62.0)
		_:
			recon_base = Vector3(0.0, 0.0, 62.0)
	recon_base = _clamp_ground_vec3(recon_base + _mission_offset)
	_recon_point = recon_base
	_recon_point.y = _find_ground_y(recon_base.x, recon_base.z) + 1.6
	_extract_point = spawn
	_extract_point.y = _find_ground_y(spawn.x, spawn.z) + 1.6
	_mission_phase = 0
	_set_flash(_txt("ФАЗА 1/2 · РОЗВІДКА: ПІДЛЕТІТЬ ДО ЗОНИ Й УТРИМАЙТЕ 3 с",
			"PHASE 1/2 · RECON: APPROACH ZONE & HOLD FOR 3s"))


func _update_mission_phases(delta: float) -> void:
	if not _mission_phase_active or _mission_finished or not _mission_started:
		return
	var drone := get_node_or_null("Drone") as Node3D
	if drone == null:
		return
	match _mission_phase:
		0:
			if drone.global_position.distance_to(_recon_point) <= 38.0:
				_mission_phase_hold += delta
				if _mission_phase_hold >= 3.0:
					_enter_strike_phase()
			else:
				_mission_phase_hold = maxf(_mission_phase_hold - delta * 2.0, 0.0)
		2:
			if drone.global_position.distance_to(_extract_point) <= 42.0:
				_mission_phase_hold += delta
				if _mission_phase_hold >= 3.0:
					_finish_mission(_txt("МІСІЮ %d/20 ВИКОНАНО — ОПЕРАТОР ПОВЕРНУВСЯ!" % Global.combat_mission,
							"MISSION %d/20 COMPLETE — OPERATOR RTB!" % Global.combat_mission))
			else:
				_mission_phase_hold = maxf(_mission_phase_hold - delta * 2.0, 0.0)


func _enter_strike_phase() -> void:
	_mission_phase = 1
	_mission_phase_hold = 0.0
	_set_flash(_txt("ФАЗА 2/2 · УДАР: ЗНИЩІТЬ УСІ ЦІЛІ", "PHASE 2/2 · STRIKE: DESTROY ALL TARGETS"))
	_radio_beat_02_sent = true
	_radio_beat_02_fallback_timer = -1.0
	_play_radio_callout(
		_txt("Борт-01, я Штаб. Координати підтверджено, поправка на вітер східний. Роботу дозволяю. Кінець зв'язку.",
			"Flight-01, HQ copies. Coordinates confirmed, adjust for east crosswind. Cleared hot. Out."),
		true, "02")


func _enter_extract_phase() -> void:
	if _mission_phase == 2:
		return
	_mission_phase = 2
	_mission_phase_hold = 0.0
	_set_flash(_txt("ФАЗА 3/3 · ВИХІД: ПОВЕРНІТЬСЯ В ЗОНУ ЕВАКУАЦІЇ", "PHASE 3/3 · EXFIL: RETURN TO BASE ZONE"))
	_radio_beat_04_sent = true
	_play_radio_callout(
		_txt("Борт-01, ураження цілі зафіксовано камерою розвідника. Відмінна робота, повертайтесь на базу.",
			"Flight-01, target destruction verified by recon feed. Good effect on target, RTB."),
		true, "04")


func _mission_phase_name() -> String:
	if not _mission_phase_active:
		return ""
	match _mission_phase:
		0:
			return "%s %d%%" % [_txt("РОЗВІДКА", "RECON"), int(clampf(_mission_phase_hold / 3.0, 0.0, 1.0) * 100.0)]
		2:
			return "%s %d%%" % [_txt("ВИХІД", "EXFIL"), int(clampf(_mission_phase_hold / 3.0, 0.0, 1.0) * 100.0)]
		_:
			return _txt("УДАР", "STRIKE")


func get_mission_phase_info() -> Dictionary:
	if not _mission_phase_active or _mission_finished:
		return {}
	match _mission_phase:
		0:
			return {"phase": 0, "pos": _recon_point, "label": _txt("РОЗВІДКА", "RECON"),
					"progress": clampf(_mission_phase_hold / 3.0, 0.0, 1.0),
					"color": VoltThemeScript.YELLOW}
		2:
			return {"phase": 2, "pos": _extract_point, "label": _txt("ВИХІД", "EXFIL"),
					"progress": clampf(_mission_phase_hold / 3.0, 0.0, 1.0),
					"color": VoltThemeScript.GOOD}
		_:
			return {"phase": 1, "label": _txt("УДАР", "STRIKE"), "color": VoltThemeScript.YELLOW}


## Radio callout hook: prefers synthesized VHF WAV lines on the dedicated Radio
## bus (`Audio.play_radio_line`) and falls back to CombatSfx radio tone bursts.
func _play_radio_callout(text: String, force := false, line_key: String = "") -> void:
	# Radio briefing removed from gameplay.
	if _radio_subtitle_panel != null:
		_radio_subtitle_panel.visible = false
	return
	var r_mode := int(Global.menu_settings.get("radio_chatter_mode", 2)) if Global != null else 2
	if r_mode == 0:
		return
	var is_start_or_end := (line_key == "01" or line_key == "04" or _mission_finished \
			or text.contains("ВИКОНАНО") or text.contains("COMPLETE") \
			or text.contains("ПРОВАЛЕНО") or text.contains("FAILED"))
	# Mode 0 mutes radio voice, mode 1 keeps only start/end lines, and mode 2
	# (the default) voices every phase/kill callout with HUD subtitles.
	var play_voice := (r_mode >= 2) or is_start_or_end
	if not force and _radio_cooldown > 0.0:
		return
	_radio_cooldown = 2.6
	var dur := 2.6
	if play_voice:
		if not line_key.is_empty() and Audio != null and Audio.has_method("play_radio_line"):
			dur = maxf(float(Audio.call("play_radio_line", line_key)), 2.2)
		elif Audio == null or not Audio.has_method("is_radio_playing") or not bool(Audio.call("is_radio_playing")):
			CombatSfxScript.play_radio(self, MenuUI.translate_text(text))
			_route_last_sfx_bus(&"Radio")
		_audio_duck_timer = maxf(dur, 2.6)
	var sub_node: Control = _radio_subtitle_panel if _radio_subtitle_panel != null else _radio_subtitle
	if _radio_subtitle != null:
		_radio_subtitle.text = "%s · %s" % [
				_txt("РАДІО", "RADIO"), MenuUI.translate_text(text)]
		if sub_node != null:
			sub_node.visible = true
		_radio_subtitle_timer = maxf(dur + 1.2, 4.4)


func _play_alert(kind: String, volume_db: float = -9.0) -> void:
	if _alert_player == null:
		return
	_alert_player.stream = CombatSfxScript.alert_stream(kind)
	_alert_player.volume_db = volume_db
	_alert_player.play()


func _mission_title() -> String:
	if Global.special_mission > 0:
		return "%s: %s — %s" % [
			_txt("СПЕЦОПЕРАЦІЯ", "SPECIAL OP"),
			Global.get_special_mission_name(Global.special_mission),
			_special_mission_hint(Global.special_mission)]
	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			return _txt("ШКОЛА ПІЛОТА: базовий курс оператора FPV",
					"FLIGHT SCHOOL: FPV Operator Basic Course")
		Global.PlayMode.TRAINING:
			if Global.combat_training:
				return _txt("БОЙОВЕ ТРЕНУВАННЯ: 3 КРОКИ ДО ПЕРШОГО УРАЖЕННЯ",
						"COMBAT TRAINING: 3 STEPS TO YOUR FIRST HIT")
			var gate_total := _rings_total
			if gate_total <= 0:
				var rt: Variant = get("_rig_gate_triggers")
				if rt is Array:
					gate_total = (rt as Array).size()
			if gate_total > 0:
				return _txt("ФРІСТАЙЛ: пролетіть усі %d ворота" % gate_total,
						"FREESTYLE: Fly through all %d gates" % gate_total)
			return _txt("ФРІСТАЙЛ: пролетіть усі ворота",
					"FREESTYLE: Fly through all gates")
		_:
			return _combat_mission_banner(Global.combat_mission)


func _special_mission_hint(mission_id: int) -> String:
	match mission_id:
		1:
			return _txt("3 ЗОНИ РОЗВІДКИ", "3 RECON ZONES")
		2:
			return _txt("СУПРОВІД КОЛОНИ", "CONVOY ESCORT")
		3:
			return _txt("ЕВАКУАЦІЯ ПІЛОТА", "PILOT EXTRACTION")
		4:
			return _txt("ДОСТАВКА ВАНТАЖУ", "CARGO DELIVERY")
		5:
			return _txt("НІЧНИЙ УДАР ПО ЗРК", "NIGHT SAM STRIKE")
		6:
			return _txt("ПРОРИВ КРІЗЬ РЕБ", "EW BREACH")
		7:
			return _txt("ТИЛОВА КОЛОНА", "REAR CONVOY")
		8:
			return _txt("РАКЕТНИЙ КОМПЛЕКС", "BALLISTIC LAUNCHER")
		9:
			return _txt("ГЛИБОКИЙ ТИЛ", "DEEP STRIKE")
		10:
			return _txt("6 ХВІЛЬ ППО", "6-WAVE AIR DEFENCE")
		11:
			return _txt("СУПРОВІД 2 КОЛОН", "DUAL CONVOY ESCORT")
		12:
			return _txt("ОБОРОНА ДО СВІТАНКУ", "HOLD UNTIL DAWN")
		13:
			return _txt("ПОШУК І ПОРЯТУНОК", "SEARCH & RESCUE")
		_:
			return _txt("СПЕЦОПЕРАЦІЯ", "SPECIAL OP")


func _combat_mission_banner(m_id: int) -> String:
	var mid := clampi(m_id, 1, 20)
	var spec := MissionCatalog.get_spec(Global.PlayMode.COMBAT, mid, 0, frontline_map, MenuUI.is_english(), Global.difficulty)
	var title := str(spec.get("title", "COMBAT SORTIE")).to_upper()
	return _txt("МІСІЯ %d/20: %s" % [mid, title], "MISSION %d/20: %s" % [mid, title])


func _finish_mission(reason: String, failed: bool = false) -> void:
	if _mission_finished:
		return
	_mission_finished = true
	_mission_failed = failed
	_mission_phase_active = false
	_special_extract_active = false
	_pending_combat_complete = false
	_pending_airframe_fail = false
	_victory_scheduled = false
	_pending_kamikaze_respawn = false
	if _special_extract_beacon != null and is_instance_valid(_special_extract_beacon):
		_special_extract_beacon.visible = false
	var loss := get_node_or_null("VtxLoss")
	if loss != null and loss.visible:
		await loss.finished
		if not is_inside_tree():
			return
	_show_results(reason)


func _compute_mission_rating(final_score: int, duration_sec: float) -> Dictionary:
	var passed := 0
	var total := 1
	match Global.play_mode:
		Global.PlayMode.TRAINING:
			passed = _rings_passed
			total = _rings_total
		Global.PlayMode.COMBAT:
			if Global.special_mission > 0:
				passed = 1 if not _mission_failed else 0
				total = 1
			else:
				passed = _mission_targets_destroyed
				total = maxi(_mission_targets_total, 1)
		_:
			passed = 1 if not _mission_failed else 0
			total = 1
	if Global.has_method("compute_rating"):
		var res := Global.compute_rating(final_score, duration_sec, passed, total, _mission_failed)
		if res is Dictionary and not (res as Dictionary).is_empty():
			return res
	if _mission_failed:
		return {"stars": 0, "rank": "C", "grade": "C"}
	var par_time := 95.0 if Global.play_mode == Global.PlayMode.TRAINING else 160.0
	if duration_sec <= par_time and final_score >= 900:
		return {"stars": 3, "rank": "S", "grade": "S"}
	if duration_sec <= par_time * 1.45 or final_score >= 500:
		return {"stars": 2, "rank": "A", "grade": "A"}
	return {"stars": 1, "rank": "B", "grade": "B"}


func _show_results(reason: String) -> void:
	if _results == null:
		return
	if _hit_status != null:
		_hit_status.hide()
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_kill_cam.cancel()
	if _touch_controls != null:
		if _touch_controls.has_method("set_enabled"):
			_touch_controls.call("set_enabled", false)
		elif _touch_controls is CanvasLayer:
			(_touch_controls as CanvasLayer).visible = false
	if _is_mobile_runtime():
		_hide_mobile_gameplay_hud()
		if _results_canvas_layer != null:
			_results_canvas_layer.visible = true
	_results.visible = true
	if _results_title != null:
		_results_title.text = MenuUI.translate_text(reason)
		_results_title.add_theme_color_override("font_color",
				VoltThemeScript.DANGER if _mission_failed else VoltThemeScript.YELLOW)
	if _results_kicker != null:
		if Global.play_mode == Global.PlayMode.COMBAT and Global.special_mission == 0:
			_results_kicker.text = _txt("МІСІЯ %d/20  //  ЗВІТ ВИЛЬОТУ",
					"MISSION %d/20  //  SORTIE DEBRIEF") % Global.combat_mission
		elif Global.play_mode == Global.PlayMode.COMBAT:
			_results_kicker.text = _txt("СПЕЦОПЕРАЦІЯ  //  ЗВІТ ВИЛЬОТУ", "SPECIAL OP  //  SORTIE DEBRIEF")
		elif Global.play_mode == Global.PlayMode.TRAINING:
			_results_kicker.text = _txt("ФРІСТАЙЛ  //  РЕЗУЛЬТАТ", "FREESTYLE  //  RESULTS")
		else:
			_results_kicker.text = _txt("ШКОЛА ПІЛОТА  //  РЕЗУЛЬТАТ", "FLIGHT SCHOOL  //  RESULTS")
		_results_kicker.add_theme_color_override("font_color",
				VoltThemeScript.DANGER if _mission_failed else VoltThemeScript.YELLOW)
	var coins_before := Progress.coins if Progress != null else 0
	var score_mult: float = Global.get_difficulty_score_multiplier() if Global.play_mode == Global.PlayMode.COMBAT else 1.0
	var final_score := int(round(_score * score_mult))
	var mission_rec: Dictionary = {}
	if Global.play_mode == Global.PlayMode.COMBAT and not _mission_failed \
			and Global.special_mission == 0:
		# Record before drawing the debrief so the campaign line shows the
		# mission that was just completed (and the newly unlocked next one).
		mission_rec = Global.record_mission_result(
				Global.combat_mission, final_score, _mission_time, Global.difficulty)
	elif Global.play_mode == Global.PlayMode.COMBAT and not _mission_failed \
			and Global.special_mission > 0:
		if Global.has_method("record_special_mission_result"):
			mission_rec = Global.record_special_mission_result(
					Global.special_mission, final_score, _mission_time, Global.difficulty)
	elif Global.play_mode == Global.PlayMode.TRAINING and not _mission_failed:
		if Global.has_method("record_training_result"):
			var map_id := frontline_map if not frontline_map.is_empty() else str(Global.menu_settings.get("selected_map", "valley"))
			mission_rec = Global.record_training_result(map_id, _mission_time, _rings_passed, _rings_total,
					_is_mobile_runtime() and not Global.combat_training)
	if not _mission_failed and Global.has_method("get_daily_challenge"):
		var daily_ch: Dictionary = Global.get_daily_challenge()
		var cur_map := frontline_map if not frontline_map.is_empty() else str(Global.menu_settings.get("selected_map", "valley"))
		var mode_matches := (int(daily_ch.get("mode", -1)) == int(Global.play_mode))
		var map_matches := (str(daily_ch.get("map", "")) == cur_map)
		var combat_ok := (Global.play_mode != Global.PlayMode.COMBAT) \
				or (Global.special_mission == 0 and Global.combat_mission >= int(daily_ch.get("mission", 1)))
		var training_ok := (Global.play_mode != Global.PlayMode.TRAINING) \
				or (_rings_total > 0 and _rings_passed >= _rings_total)
		if mode_matches and map_matches and combat_ok and training_ok \
				and not bool(daily_ch.get("completed", false)):
			Global.mark_daily_challenge_completed()
			final_score += int(daily_ch.get("bonus_score", 0))
	var gc := get_node_or_null("/root/GameCenter")
	if gc != null and not _mission_failed and gc.has_method("submit_score"):
		gc.call("submit_score", final_score)
	var rating := _compute_mission_rating(final_score, _mission_time)
	var best_line := ""
	var campaign_line := ""
	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			best_line = _txt(
				"ШКОЛА ПІЛОТА    КУРС ПРОЙДЕНО (10/10 МОДУЛІВ)\nКВАЛІФІКАЦІЯ     ОПЕРАТОР УДАРНОГО FPV",
				"FLIGHT SCHOOL    COURSE COMPLETE (10/10 MODULES)\nQUALIFICATION    FPV STRIKE OPERATOR")
		Global.PlayMode.TRAINING:
			var ghost_tag := _txt(" · ПРИВИД ЗБЕРЕЖЕНО", " · GHOST SAVED") if not _ghost_record_samples.is_empty() else ""
			var new_best_tag := _txt(" ★ НОВИЙ РЕКОРД!", " ★ NEW BEST!") if bool(mission_rec.get("new_best", false)) else ""
			var best_sec := float(mission_rec.get("best_time", 0.0))
			var rec_line := "\n%s %s" % [_txt("РЕКОРД ЧАСУ     ", "BEST LAP        "), _format_time(best_sec)] if best_sec > 0.0 else ""
			best_line = "%s   %d / %d%s%s%s" % [
				_txt("ВОРОТА          ", "GATES           "), _rings_passed, _rings_total, ghost_tag, new_best_tag, rec_line]
		_:
			if Global.special_mission > 0:
				var outcome := _txt("ПРОВАЛЕНО", "FAILED") if _mission_failed else _txt("ВИКОНАНО", "COMPLETED")
				var special_title := "%s «%s»" % [
					_txt("СПЕЦОПЕРАЦІЯ", "SPECIAL OP"),
					Global.get_special_mission_name(Global.special_mission)]
				match Global.special_mission:
					1:
						best_line = "%s\n%s %d/3 · %s" % [
							special_title, _txt("ЗОНИ           ", "ZONES          "), _special_index, outcome]
					2:
						best_line = "%s\n%s %s" % [special_title, _txt("КОЛОНА         ", "CONVOY         "), outcome]
					3:
						best_line = "%s\n%s %s" % [special_title, _txt("ПІЛОТ          ", "PILOT          "), outcome]
					4:
						best_line = "%s\n%s %s" % [special_title, _txt("ВАНТАЖ         ", "CARGO          "), outcome]
					11:
						best_line = "%s\n%s %s" % [special_title, _txt("КОЛОНИ (2)     ", "CONVOYS (2)    "), outcome]
					13:
						best_line = "%s\n%s %s" % [special_title, _txt("ЕКІПАЖ         ", "CREW           "), outcome]
					_:
						best_line = "%s\n%s %d/%d · %s" % [
							special_title, _txt("ЦІЛІ           ", "TARGETS        "),
							_mission_targets_destroyed, _mission_targets_total, outcome]
						if Global.special_mission == 10:
							best_line += _txt(" · ПРОРИВИ %d", " · BREACHES %d") % _intercept_leaks
			else:
				best_line = "%s\n%s %d / %d" % [
					_combat_mission_banner(Global.combat_mission),
					_txt("ЗНИЩЕНО ЦІЛЕЙ   ", "TARGETS DESTROYED "),
					_mission_targets_destroyed, _mission_targets_total
				]
				if not _mission_failed:
					var completed := Global.campaign_completed_count()
					var stars_total := Global.campaign_stars_total()
					if Global.campaign_is_complete():
						campaign_line = _txt(
							"КАМПАНІЯ        20/20 · ★ %d/60 · ЗАВЕРШЕНО\n" % stars_total,
							"CAMPAIGN        20/20 · ★ %d/60 · COMPLETED\n" % stars_total)
						if _results_title != null:
							_results_title.text = _txt(
								"ОПЕРАЦІЮ ЗАВЕРШЕНО — КАМПАНІЮ ПРОЙДЕНО!",
								"OPERATION COMPLETE — CAMPAIGN FINISHED!")
					else:
						campaign_line = _txt(
							"КАМПАНІЯ        %d/20 · ★ %d/60 · ДАЛІ: TAC-%02d\n" % [
								completed, stars_total, Global.campaign_unlocked_mission()],
							"CAMPAIGN        %d/20 · ★ %d/60 · NEXT: TAC-%02d\n" % [
								completed, stars_total, Global.campaign_unlocked_mission()])
	var can_next: bool = (Global.play_mode == Global.PlayMode.COMBAT \
			and Global.special_mission == 0 and not _mission_failed \
			and Global.combat_mission < 20 \
			and Global.is_mission_unlocked(Global.combat_mission + 1))
	if _next_mission_btn != null:
		_next_mission_btn.visible = can_next
		_next_mission_btn.text = "%s TAC-%02d  →" % [
			_txt("БРИФІНГ", "BRIEFING"), mini(Global.combat_mission + 1, 20)]
	if _results_lb_btn != null:
		_results_lb_btn.visible = (gc != null)
	var diff_line := "%s %s (x%.2f)\n" % [
		_txt("СКЛАДНІСТЬ      ", "DIFFICULTY      "), Global.get_difficulty_name(), score_mult] \
		if Global.play_mode == Global.PlayMode.COMBAT else ""
	var stars_count: int = int(rating.get("stars", int(mission_rec.get("stars", 1))))
	var grade_str := str(rating.get("rank", rating.get("grade", "S" if stars_count >= 3 else ("A" if stars_count == 2 else "B"))))
	var stars_str := ""
	for _s in range(clampi(stars_count, 0, 3)):
		stars_str += "★"
	while stars_str.length() < 3:
		stars_str += "☆"
	var award_line := ""
	if Global.play_mode == Global.PlayMode.TUTORIAL:
		award_line = _txt(
			"НАГОРОДА         ★★★ ЗОЛОТИЙ СЕРТИФІКАТ ОПЕРАТОРА [S]\n",
			"AWARD            ★★★ GOLD OPERATOR CERTIFICATE [S]\n")
		if _flight_school != null:
			award_line += _txt(
				"МОДУЛІ           %d/%d\nПОВТОРІВ         %d\nДОВІДКА          %d\n" % [
					FlightSchool.TOTAL_MODULES, FlightSchool.TOTAL_MODULES,
					_flight_school.retries, _flight_school.help_opens],
				"MODULES          %d/%d\nRETRIES          %d\nHELP             %d\n" % [
					FlightSchool.TOTAL_MODULES, FlightSchool.TOTAL_MODULES,
					_flight_school.retries, _flight_school.help_opens])
		Global.set_tutorial_completed(true)
		if _results_title != null:
			_results_title.text = _txt("ШКОЛУ ПІЛОТА ЗАВЕРШЕНО!", "FLIGHT SCHOOL COMPLETE!")
			_results_title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	elif Global.special_mission > 0:
		award_line = "%s %s · %s [%s]\n" % [
			_txt("РЕЙТИНГ         ", "RATING          "),
			stars_str,
			_txt("ОПЕРАЦІЮ ПРОВАЛЕНО" if _mission_failed else "ОПЕРАЦІЮ ВИКОНАНО",
				"OPERATION FAILED" if _mission_failed else "OPERATION COMPLETE"),
			grade_str]
	elif Global.play_mode == Global.PlayMode.COMBAT and not _mission_failed:
		var m_stars: int = int(mission_rec.get("stars", stars_count))
		var m_grade := "S" if m_stars >= 3 else ("A" if m_stars == 2 else "B")
		var m_stars_str := "★".repeat(clampi(m_stars, 1, 3)) + "☆".repeat(maxi(0, 3 - m_stars))
		match m_stars:
			3:
				award_line = "%s %s %s [%s]\n" % [
					_txt("НАГОРОДА        ", "AWARD           "), m_stars_str,
					_txt("ЗОЛОТА ЗІРКА (АС)", "GOLD STAR (ACE)"), m_grade]
			2:
				award_line = "%s %s %s [%s]\n" % [
					_txt("НАГОРОДА        ", "AWARD           "), m_stars_str,
					_txt("СРІБНА ВІДЗНАКА", "SILVER CITATION"), m_grade]
			_:
				award_line = "%s %s %s [%s]\n" % [
					_txt("НАГОРОДА        ", "AWARD           "), m_stars_str,
					_txt("БРОНЗОВА ВІДЗНАКА", "BRONZE CITATION"), m_grade]
	elif not _mission_failed:
		award_line = "%s %s [%s]\n" % [
			_txt("РЕЙТИНГ         ", "RATING          "), stars_str, grade_str]
	var cs_res := get_node_or_null("CombatSystem")
	var cs_drops: int = int(cs_res.get("drops_count")) if (cs_res != null and cs_res.get("drops_count") != null) else 0
	var drops_total := _payload_drops + cs_drops
	var hits_total := _payload_hits
	var armor_kills := int(_kills.get(Vehicle.Kind.TANK, 0)) \
			+ int(_kills.get(Vehicle.Kind.BMP, 0)) \
			+ int(_kills.get(Vehicle.Kind.APC, 0))
	var aa_kills := int(_kills.get(Vehicle.Kind.SAM, 0)) + int(_kills.get("AA", 0))
	var inf_kills := int(_kills.get("INF", 0))
	var air_kills := int(_kills.get("INTERCEPTOR", 0)) + int(_kills.get(Vehicle.Kind.HELI, 0)) \
			+ int(_kills.get(Vehicle.Kind.SHAHED, 0)) \
			+ int(_kills.get(Vehicle.Kind.TRUCK, 0))
	var acc_text := "—"
	if drops_total > 0:
		var hits_clamped := mini(hits_total, drops_total)
		var acc_pct := int(round(100.0 * float(hits_clamped) / float(maxi(drops_total, 1))))
		acc_text = "%d%% (%d/%d)" % [acc_pct, hits_clamped, drops_total]
	var breakdown_line := ""
	if Global.play_mode == Global.PlayMode.COMBAT:
		breakdown_line = "%s %s %d · %s %d · %s %d · %s %d\n%s %s\n" % [
			_txt("ЗНИЩЕНО         ", "KILLS           "),
			_txt("БРОНЯ", "ARMOR"), armor_kills,
			_txt("ППО", "AA"), aa_kills,
			_txt("ПІХОТА", "INF"), inf_kills,
			_txt("ПОВІТРЯ/ТИЛ", "AIR/TRK"), air_kills,
			_txt("ТОЧНІСТЬ        ", "ACCURACY        "), acc_text,
		]
	var mission_bonus := 0 if _mission_failed else (250 if Global.play_mode == Global.PlayMode.COMBAT else 100)
	var xp_gain := maxi(0, int(round(float(final_score) / 4.0)) + mission_bonus)
	if Global.has_method("record_sortie_career"):
		var career_raw = Global.call("record_sortie_career", xp_gain, {
			"armor": armor_kills,
			"aa": aa_kills,
			"infantry": inf_kills,
			"air": air_kills,
		}, hits_total, drops_total)
		if career_raw is Dictionary and _results_career_label != null and _results_career_bar != null:
			var cinfo := career_raw as Dictionary
			var rank_name := String(cinfo.get("rank_en" if _is_en() else "rank_ua", ""))
			var total_xp := int(cinfo.get("xp", xp_gain))
			var next_xp := int(cinfo.get("next_xp", total_xp))
			var promoted := bool(cinfo.get("promoted", false))
			var promo_tag := _txt("  ★ ПІДВИЩЕННЯ!", "  ★ PROMOTED!") if promoted else ""
			var xp_progress := clampf(float(cinfo.get("progress", 0.0)) * 100.0, 0.0, 100.0)
			if next_xp > total_xp:
				_results_career_label.text = "%s: %s  ·  +%d XP (%d / %d XP)%s" % [
					_txt("ЗВАННЯ", "RANK"), rank_name, xp_gain, total_xp, next_xp, promo_tag]
			else:
				_results_career_label.text = "%s: %s  ·  +%d XP (%d XP MAX)%s" % [
					_txt("ЗВАННЯ", "RANK"), rank_name, xp_gain, total_xp, promo_tag]
			_results_career_label.visible = true
			_results_career_bar.value = xp_progress
			_results_career_bar.visible = true
	var score_label := _txt("БОЙОВІ ОЧКИ     ", "COMBAT SCORE    ")
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		score_label = _txt("ОЧКИ ФРІСТАЙЛУ  ", "FREESTYLE SCORE ")
	elif Global.play_mode != Global.PlayMode.COMBAT:
		score_label = _txt("ОЧКИ ПІЛОТА     ", "PILOT SCORE     ")
	var coins_gained := maxi(0, (Progress.coins if Progress != null else 0) - coins_before)
	if not _mission_failed and _results_kicker != null and Global.play_mode == Global.PlayMode.COMBAT:
		_results_kicker.text += " · +%d CR / +%d XP" % [coins_gained, xp_gain]
	var coins_total_now := Progress.coins if Progress != null else 0
	var coins_line := ""
	if not _mission_failed and Progress != null:
		var coin_detail := ("+%d (%s: %d)" % [coins_gained, _txt("всього", "total"), coins_total_now]) \
				if coins_gained > 0 else _txt("+0 (ліміт дня)", "+0 (daily cap)")
		coins_line = "\n%s %s" % [_txt("МОНЕТИ          ", "COINS           "), coin_detail]
	_results_stats.text = "%s\n%s%s%s%s%s %s\n%s %d%s" % [
			best_line, diff_line, award_line, campaign_line, breakdown_line,
			_txt("ЧАС ПОЛЬОТУ     ", "FLIGHT TIME     "), _format_time(_mission_time),
			score_label, final_score, coins_line]
	if _is_mobile_runtime() and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		_refresh_arcade_summary(mission_rec, final_score, coins_gained)
	if _results_retry_btn != null:
		VoltThemeScript.apply_button_variant(_results_retry_btn,
				"secondary" if can_next else "primary", 12, 16, 10)
		_results_retry_btn.add_theme_font_size_override("font_size", 15)
	if _results_panel != null:
		VoltThemeScript.animate_pop_in(_results_panel, 0.18)
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if can_next and _next_mission_btn != null:
		_next_mission_btn.grab_focus()
	elif _results_retry_btn != null:
		_results_retry_btn.grab_focus()


func _hide_mobile_gameplay_hud() -> void:
	# The debrief has its own top-priority CanvasLayer.  Hide every flight-only
	# layer explicitly so neither the game OSD nor touch controls show beneath it.
	if _hud != null:
		_hud.visible = false
	for node_name in ["CombatHUD", "Help", "FPVOverlay"]:
		var ui_node := get_node_or_null(node_name)
		if ui_node is CanvasLayer:
			(ui_node as CanvasLayer).visible = false
		elif ui_node is CanvasItem:
			(ui_node as CanvasItem).visible = false
	var drone := get_node_or_null("Drone")
	if drone != null:
		var drone_hud = drone.get("hud")
		if drone_hud is CanvasItem:
			(drone_hud as CanvasItem).visible = false
	if _touch_controls != null:
		if _touch_controls.has_method("set_enabled"):
			_touch_controls.call("set_enabled", false)
		elif _touch_controls is CanvasLayer:
			(_touch_controls as CanvasLayer).visible = false


func _on_next_mission_pressed() -> void:
	if not FullVersion.mission_allowed(Global.combat_mission + 1) or not FullVersion.allows("map_" + _get_current_map_id()):
		FullVersion.show_offer()
		return
	if Audio != null and Audio.has_method("stop_radio"):
		Audio.call("stop_radio")
	Audio.prepare_for_map_load()
	get_tree().paused = false
	Global.combat_mission = clampi(Global.combat_mission + 1, 1, 20)
	Global.chain_briefing_pending = true
	if _results != null:
		_results.visible = false
	if not scene_file_path.is_empty():
		var sl := get_node_or_null("/root/SceneLoader")
		if sl != null and sl.has_method("start_level_load"):
			sl.call("start_level_load", scene_file_path, _get_current_map_id(),
					Global.play_mode, Global.combat_mission, Global.get_difficulty_name(), true)
		else:
			AsyncSceneLoaderScript.load_level_async(get_tree(), scene_file_path, _get_current_map_id(),
					Global.play_mode, Global.combat_mission, Global.get_difficulty_name(), true)
	else:
		_show_loading_card(Global.combat_mission)
		get_tree().reload_current_scene()


func _on_retry_pressed() -> void:
	if not FullVersion.allows("map_" + _get_current_map_id()) \
			or not FullVersion.allows(Progress.drone_unlock_id(Global.drone_preset)) \
			or (Global.play_mode == Global.PlayMode.COMBAT and not FullVersion.mission_allowed(Global.combat_mission, Global.special_mission)):
		FullVersion.show_offer()
		return
	if Audio != null and Audio.has_method("stop_radio"):
		Audio.call("stop_radio")
	Audio.prepare_for_map_load()
	get_tree().paused = false
	if _results != null:
		_results.visible = false
	if not scene_file_path.is_empty():
		var sl := get_node_or_null("/root/SceneLoader")
		if sl != null and sl.has_method("start_level_load"):
			sl.call("start_level_load", scene_file_path, _get_current_map_id(),
					Global.play_mode, Global.combat_mission, Global.get_difficulty_name(), true)
		else:
			AsyncSceneLoaderScript.load_level_async(get_tree(), scene_file_path, _get_current_map_id(),
					Global.play_mode, Global.combat_mission, Global.get_difficulty_name(), true)
	else:
		_show_loading_card(Global.combat_mission)
		get_tree().reload_current_scene()


func _show_loading_card(mission_id: int) -> void:
	if get_tree().root.get_node_or_null("GlobalLoadingOverlay") != null:
		return
	var map_name := str(Global.menu_settings.get("selected_map", "industrial"))
	var overlay: Dictionary = LoadingScreen.build(Global.PlayMode.COMBAT,
			mission_id, map_name, Global.get_difficulty_name(), true)
	var layer := overlay["layer"] as CanvasLayer
	if layer == null:
		return
	get_tree().root.add_child(layer)
	LoadingScreen.set_progress(get_tree(), 35.0)


func _on_menu_pressed() -> void:
	if Audio != null and Audio.has_method("stop_radio"):
		Audio.call("stop_radio")
	get_tree().paused = false
	# Phones must return to the finger-sized tactical menu, never the desktop
	# video home screen.  This is the results-screen / mission-menu path; the
	# pause overlay has its own mobile-aware exit.
	var target := MOBILE_MENU if MenuUI.is_mobile_ui() else MAIN_MENU
	var sl := get_node_or_null("/root/SceneLoader")
	if sl != null and sl.has_method("start_menu_load"):
		sl.call("start_menu_load", target)
	else:
		MemoryManagerScript.prepare_for_map_switch("menu", true)
		get_tree().change_scene_to_file(target)


# ------------------------------------------------------------------ triggers
func _hide_legacy_freestyle_gates() -> void:
	var count := 0
	for node in find_children("FreestyleGate*", "Node3D", true, false):
		var n := node as Node3D
		if n != null and n != self:
			n.visible = false
			_disable_collisions_recursive(n)
			count += 1
	for node in find_children("Gate_*", "Node3D", true, false):
		var n := node as Node3D
		if n != null and n != self and not n.name.begins_with("FreestyleGate"):
			n.visible = false
			_disable_collisions_recursive(n)
			count += 1
	for node in find_children("FPV_Gate*", "Node3D", true, false):
		var n := node as Node3D
		if n != null and n != self:
			n.visible = false
			_disable_collisions_recursive(n)
			count += 1
	for node in find_children("Stunt_Ring*", "Node3D", true, false):
		var n := node as Node3D
		if n != null and n != self:
			n.visible = false
			_disable_collisions_recursive(n)
			count += 1
	if count > 0:
		print("[FREESTYLE] legacy gates hidden=", count)


func _make_ring(position: Vector3, radius: float, _color: Color,
		yaw: float = 0.0) -> Area3D:
	var area := Area3D.new()
	area.position = position
	area.rotation.y = yaw
	area.collision_layer = 0
	area.collision_mask = 1
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius + 0.8
	col.shape = sphere
	area.add_child(col)
	var mesh := MeshInstance3D.new()
	mesh.name = "GatePanel"
	mesh.mesh = FreestyleCourseScript.build_horizon_gate_mesh(1.0, false)
	mesh.scale = Vector3.ONE * radius
	var frame_mat := FreestyleCourseScript.create_horizon_face_material(FreestyleCourseScript.GATE_PINK)
	mesh.set_surface_override_material(0, FreestyleCourseScript.create_horizon_bezel_material())
	mesh.set_surface_override_material(1, frame_mat)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	area.add_child(mesh)
	var glow := MeshInstance3D.new()
	glow.name = "InnerGlow"
	glow.mesh = FreestyleCourseScript.build_horizon_halo_mesh(1.0, false)
	glow.scale = Vector3.ONE * radius
	var glow_mat := FreestyleCourseScript._glow_material(FreestyleCourseScript.GATE_PINK_HOT)
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	area.add_child(glow)
	area.set_meta("ring_material", frame_mat)
	area.set_meta("ring_frame_mat", frame_mat)
	area.set_meta("ring_glow_mat", glow_mat)
	area.set_meta("ring_base_color", FreestyleCourseScript.GATE_PINK)
	_triggers.add_child(area)
	return area


func _queue_training_ring_spawn() -> void:
	if _training_ring_spawn_queued:
		return
	_training_ring_spawn_queued = true
	call_deferred("_spawn_training_rings_after_world_sync")


func _spawn_training_rings_after_world_sync() -> void:
	# StaticBody3D colliders added during map construction are not queryable until
	# the next physics frame.  Waiting here makes placement consistent on every map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_training_ring_spawn_queued = false
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training \
			and not _mission_finished:
		_spawn_training_rings()


func _training_ring_position(i: int) -> Vector3:
	if _training_ring_positions.size() == 24:
		return _training_ring_positions[posmod(i, _training_ring_positions.size())]
	var xz := _training_ring_candidate_xz(i, 0)
	return Vector3(xz.x, _find_ground_y(xz.x, xz.y) + 25.0, xz.y)


func _training_ring_candidate_xz(i: int, attempt: int) -> Vector2:
	var angle := TAU * float(i % 24) / 24.0
	var course_radius := 98.0 if frontline_map.is_empty() else 124.0
	var radius := course_radius + 9.0 * sin(angle * 2.0 + 0.35)
	var radial := Vector2(cos(angle), sin(angle))
	var tangent := Vector2(-radial.y, radial.x)
	var z_scale := 0.90 if frontline_map.is_empty() else 0.88
	var base := Vector2(radial.x * radius, radial.y * radius * z_scale)
	var offset := Vector2.ZERO
	match attempt:
		1: offset = radial * 15.0
		2: offset = -radial * 15.0
		3: offset = tangent * 15.0
		4: offset = -tangent * 15.0
		5: offset = (radial + tangent).normalized() * 23.0
		6: offset = (radial - tangent).normalized() * 23.0
		7: offset = -tangent * 28.0
		8: offset = radial * 30.0
		9: offset = -radial * 30.0
		10: offset = tangent * 30.0
		11: offset = (radial + tangent).normalized() * 36.0
		12: offset = (radial - tangent).normalized() * 36.0
		13: offset = tangent * 48.0
		14: offset = -tangent * 48.0
		15: offset = (radial + tangent).normalized() * 52.0
		16: offset = (radial - tangent).normalized() * 52.0
	return base + offset


func _training_ring_map_clearance(x: float, z: float) -> bool:
	if absf(x) > MAP_GROUND_SAFE - 9.5 or absf(z) > MAP_GROUND_SAFE - 9.5:
		return false
	if frontline_map.is_empty():
		return true
	if not _is_ground_spot_clear(x, z):
		return false
	var p := Vector2(x, z)
	var site: Dictionary = FrontlineTerrainScript.HALL_SITES.get(frontline_map, {})
	if not site.is_empty():
		var center: Vector2 = site["center"]
		var half: Vector2 = site["half"]
		if absf(x - center.x) < half.x + 9.5 and absf(z - center.y) < half.y + 9.5:
			return false
	for structure in FrontlineTerrainScript.STRUCT_AO_CIRCLES.get(frontline_map, []):
		var item: Vector3 = structure
		if p.distance_to(Vector2(item.x, item.y)) < item.z + 9.5:
			return false
	# The reservation list also covers handcrafted GLBs and procedural yards
	# whose collision meshes do not have a corresponding AO-circle entry.
	for reserved in FrontlineTerrainScript.get_reserved_areas():
		var center: Vector2 = reserved.get("pos", Vector2.ZERO)
		var radius := float(reserved.get("radius", 0.0))
		if p.distance_to(center) < radius + 9.5:
			return false
	# Moving industrial cranes sweep a large volume.  Avoid their complete
	# operating envelopes, not only the frame's position on the spawn frame.
	if frontline_map == "industrial":
		for hall_site in [
			{"center": Vector2(-120.0, -40.0), "half": Vector2(38.0, 24.0)},
			{"center": Vector2(-30.0, -120.0), "half": Vector2(31.0, 21.0)},
		]:
			var center: Vector2 = hall_site["center"]
			var half: Vector2 = hall_site["half"]
			if absf(x - center.x) < half.x and absf(z - center.y) < half.y:
				return false
		if p.distance_to(Vector2(85.0, -95.0)) < 76.0:
			return false
		if p.distance_to(Vector2(45.0, -40.0)) < 50.0:
			return false
	# Promzona gantry and tower cranes sweep the north yard; keep detached
	# checkpoints out of both full operating envelopes.
	if frontline_map == "promzona_plavni":
		if p.distance_to(Vector2(105.0, -105.0)) < 76.0:
			return false
		if p.distance_to(Vector2(-150.0, -210.0)) < 76.0:
			return false
	return true


func _training_ring_ground_height(x: float, z: float) -> float:
	var highest := _find_ground_y(x, z)
	for offset_x in [-8.0, 0.0, 8.0]:
		for offset_z in [-8.0, 0.0, 8.0]:
			var sx := x + float(offset_x)
			var sz := z + float(offset_z)
			if frontline_map.is_empty() or _is_authored_glb_map():
				highest = maxf(highest, _find_ground_y(sx, sz))
			else:
				highest = maxf(highest,
						FrontlineTerrainScript.height_at(frontline_map, sx, sz))
				highest = maxf(highest,
						FrontlineTerrainScript.mesh_surface_height(frontline_map, sx, sz))
	return highest


func _training_ring_overlaps_world(pos: Vector3, clearance: BoxShape3D) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.transform = Transform3D(Basis.IDENTITY, pos)
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var excludes: Array[RID] = []
	var drone := get_node_or_null("Drone")
	if drone is CollisionObject3D:
		excludes.append((drone as CollisionObject3D).get_rid())
	query.exclude = excludes
	return not world.direct_space_state.intersect_shape(query, 12).is_empty()


func _training_ring_spacing_ok(pos: Vector3) -> bool:
	for previous in _training_ring_positions:
		var horizontal := Vector2(pos.x - previous.x, pos.z - previous.z)
		if horizontal.length() < 17.0:
			return false
	return true


func _find_training_ring_fallback(i: int, clearance: BoxShape3D) -> Vector3:
	var base := _training_ring_candidate_xz(i, 0)
	# Search an expanding local spiral first so a relocated checkpoint still
	# follows the course smoothly around a hall, landmark or tree line.
	for shell in range(1, 8):
		var offset_radius := float(shell) * 12.0
		for sample in range(16):
			var angle := TAU * float(sample) / 16.0 + float(i) * 0.11
			var xz := base + Vector2(cos(angle), sin(angle)) * offset_radius
			if not _training_ring_map_clearance(xz.x, xz.y):
				continue
			var ground := _training_ring_ground_height(xz.x, xz.y)
			for altitude in [40.0, 48.0, 56.0]:
				var candidate := Vector3(xz.x, ground + float(altitude), xz.y)
				if _training_ring_spacing_ok(candidate) \
						and not _training_ring_overlaps_world(candidate, clearance):
					return candidate
	# A deterministic arena-wide grid is the last resort; it is still clear of
	# map landmarks and prior gates, and avoids silently stacking at the origin.
	for row in range(-6, 7):
		for column in range(-6, 7):
			var xz := Vector2(float(column) * 21.0, float(row) * 21.0)
			if not _training_ring_map_clearance(xz.x, xz.y):
				continue
			var ground := _training_ring_ground_height(xz.x, xz.y)
			var candidate := Vector3(xz.x, ground + 56.0, xz.y)
			if _training_ring_spacing_ok(candidate) \
					and not _training_ring_overlaps_world(candidate, clearance):
				return candidate
	var last_resort := Vector3(base.x, _training_ring_ground_height(base.x, base.y) + 56.0, base.y)
	for _lift in range(5):
		if not _training_ring_overlaps_world(last_resort, clearance):
			return last_resort
		last_resort.y += 8.0
	return last_resort


func _collect_freestyle_landmark_aabbs() -> Array[AABB]:
	var out: Array[AABB] = []
	var queue: Array[Node] = [self]
	while not queue.is_empty():
		var cur: Node = queue.pop_back()
		if cur == null or not is_instance_valid(cur):
			continue
		var nm := String(cur.name)
		var lower := nm.to_lower()
		# Keep HeroHall / Hall_* fly-through sites eligible for authored hall gates,
		# while collecting solid non-hall landmarks (towers, lighthouses, hangars, fuel depots, etc.).
		if nm == "HeroHall" or nm.begins_with("Hall_") or nm == "TrainingRings" \
				or nm == "ContactShadows" or nm == "Drone" or cur is Vehicle \
				or nm in ["FrontlineGround", "Ground", "GroundBody", "Terrain", "AirportGround"]:
			continue
		var is_landmark_root := nm.begins_with("POI_") or nm.begins_with("MobileHero") \
				or nm.begins_with("AirportLandmark_") or nm == "WetlandsBarge" \
				or lower.contains("crane") or lower.contains("silo") or lower.contains("tower")
		if not is_landmark_root:
			for c in cur.get_children():
				if String(c.name) == "SculptedCol":
					is_landmark_root = true
					break
		if is_landmark_root and cur is Node3D:
			var merged := AABB()
			var has_box := false
			var sub_stack: Array[Node] = [cur]
			while not sub_stack.is_empty():
				var sub: Node = sub_stack.pop_back()
				if sub is MeshInstance3D and (sub as MeshInstance3D).visible:
					var mi := sub as MeshInstance3D
					if mi.mesh != null:
						var local_bb := mi.get_aabb()
						if local_bb.size.length_squared() > 0.01:
							var xf := mi.global_transform
							var world_bb := AABB()
							var first_pt := true
							for xi in [0.0, 1.0]:
								for yi in [0.0, 1.0]:
									for zi in [0.0, 1.0]:
										var corner := xf * (local_bb.position + Vector3(
												local_bb.size.x * float(xi),
												local_bb.size.y * float(yi),
												local_bb.size.z * float(zi)))
										if first_pt:
											world_bb = AABB(corner, Vector3.ZERO)
											first_pt = false
										else:
											world_bb = world_bb.expand(corner)
							if world_bb.size.x < 120.0 and world_bb.size.z < 120.0:
								if not has_box:
									merged = world_bb
									has_box = true
								else:
									merged = merged.merge(world_bb)
				for ch in sub.get_children():
					sub_stack.append(ch)
			if has_box:
				out.append(merged)
			continue
		for ch in cur.get_children():
			queue.append(ch)
	return out


## Terrain probe used by the freestyle course.  On Promzona/Plavni the two
## bridge decks are treated as walkable/flyable ground instead of canal bed.
func _freestyle_ground_height(x: float, z: float) -> float:
	var gy := _find_ground_y(x, z)
	if frontline_map == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var on_bridge := (absf(x + 110.0) < 10.5 or absf(x - 110.0) < 10.5) \
				and absf(z - canal_z) < 24.0
		if on_bridge:
			gy = maxf(gy, 1.15)
	return gy


func _freestyle_gate_clear(pos: Vector3, radius: float,
		dir: Vector3 = Vector3.ZERO) -> bool:
	var gy := _freestyle_ground_height(pos.x, pos.z)
	if frontline_map == "uman":
		if has_method("_uman_is_water") and bool(call("_uman_is_water", pos)) and pos.y < 2.2:
			return false
	elif frontline_map == "wetlands":
		var wl := _map_water_level()
		if pos.y - maxf(gy, wl) < 2.8:
			return false
	elif frontline_map == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(pos.x * 0.012)
		var on_bridge := (absf(pos.x + 110.0) < 10.5 or absf(pos.x - 110.0) < 10.5) \
				and absf(pos.z - canal_z) < 24.0
		if not on_bridge:
			var wl := _map_water_level()
			if pos.y - maxf(gy, wl) < 2.8:
				return false
	elif frontline_map == "industrial":
		if Vector2(pos.x - 85.0, pos.z + 95.0).length() < 36.0 and pos.y - gy < 34.0:
			return false
		if absf(pos.x - 45.0) < 38.0 and absf(pos.z + 40.0) < 26.0 and pos.y - gy < 26.0:
			return false
	var gate_box := AABB(
			pos - Vector3(radius + 1.4, radius + 1.0, radius + 1.4),
			Vector3((radius + 1.4) * 2.0, (radius + 1.0) * 2.0, (radius + 1.4) * 2.0))
	if not _freestyle_course_authored:
		for lbox in _freestyle_landmark_aabbs:
			if gate_box.intersects(lbox):
				return false
	var world := get_world_3d()
	if world == null:
		return true
	var space := world.direct_space_state
	if space == null:
		return true
	var excludes: Array[RID] = []
	var drone := get_node_or_null("Drone")
	if drone is CollisionObject3D:
		excludes.append((drone as CollisionObject3D).get_rid())
	var probe_offsets: Array[Vector3] = [Vector3.ZERO]
	var probe_radii: Array[float] = []
	if _freestyle_course_authored:
		# Authored gates sit inside real openings; check the trigger volume
		# with a drone-sized sphere instead of a comfort corridor.
		probe_radii.append(minf(0.62, maxf(0.35, pos.y - gy - 0.30)))
	else:
		probe_radii.append(minf(radius + 0.6, maxf(1.8, pos.y - gy - 0.45)))
	var fwd := dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
	if not _freestyle_course_authored and dir.length_squared() > 0.1:
		for dist in [-4.8, 4.8]:
			var pt := pos + fwd * float(dist)
			var pt_gy := _freestyle_ground_height(pt.x, pt.z)
			if pt.y - pt_gy >= 2.2:
				probe_offsets.append(fwd * float(dist))
				probe_radii.append(minf(radius * 0.62, maxf(1.5, pt.y - pt_gy - 0.35)))
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if not _freestyle_course_authored and flat_fwd.length_squared() > 0.01:
		var right_axis := flat_fwd.normalized().cross(Vector3.UP).normalized()
		var rim_offsets: Array[Vector3] = [
			right_axis * (radius * 0.70),
			-right_axis * (radius * 0.70),
			Vector3.UP * (radius * 0.60),
			Vector3.DOWN * (radius * 0.60),
		]
		for off in rim_offsets:
			var rpt: Vector3 = pos + off
			var rgy := _find_ground_y(rpt.x, rpt.z)
			if rpt.y - rgy >= 1.6:
				probe_offsets.append(off)
				probe_radii.append(1.35)
	for pi in range(probe_offsets.size()):
		var pt := pos + probe_offsets[pi]
		var shape := SphereShape3D.new()
		shape.radius = probe_radii[pi]
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, pt)
		query.collision_mask = 1
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.exclude = excludes
		for hit in space.intersect_shape(query, 8):
			var col = hit.get("collider")
			if col is CollisionObject3D:
				var nm := str((col as CollisionObject3D).name)
				if nm == "UmanSafetyGround" or nm.begins_with("UmanGround") \
						or nm.begins_with("ApronAndRunway_") \
						or nm in ["FrontlineGround", "Ground", "GroundBody", "Terrain", "AirportGround"]:
					continue
			return false
	return true


## Lift / nudge a gate until its opening and entry/exit corridor are clear of trees, walls, cranes and water.
func _freestyle_clear_gate_positions(specs: Array[Dictionary]) -> void:
	_freestyle_landmark_aabbs = _collect_freestyle_landmark_aabbs()
	var moves: Array[Vector3] = [
		Vector3(3.5, 0.0, 0.0), Vector3(-3.5, 0.0, 0.0),
		Vector3(0.0, 0.0, 3.5), Vector3(0.0, 0.0, -3.5),
		Vector3(7.0, 0.5, 0.0), Vector3(-7.0, 0.5, 0.0),
		Vector3(0.0, 0.5, 7.0), Vector3(0.0, 0.5, -7.0),
		Vector3(11.0, 1.5, 0.0), Vector3(-11.0, 1.5, 0.0),
		Vector3(0.0, 1.5, 11.0), Vector3(0.0, 1.5, -11.0),
		Vector3(14.0, 2.0, 14.0), Vector3(-14.0, 2.0, -14.0),
		Vector3(14.0, 2.0, -14.0), Vector3(-14.0, 2.0, 14.0),
		Vector3(20.0, 2.5, 0.0), Vector3(-20.0, 2.5, 0.0),
		Vector3(0.0, 2.5, 20.0), Vector3(0.0, 2.5, -20.0),
		Vector3(24.0, 3.0, 12.0), Vector3(-24.0, 3.0, -12.0),
		Vector3(12.0, 3.0, -24.0), Vector3(-12.0, 3.0, 24.0),
		Vector3(28.0, 3.5, 0.0), Vector3(-28.0, 3.5, 0.0),
		Vector3(0.0, 3.5, 28.0), Vector3(0.0, 3.5, -28.0),
		Vector3.UP * 3.5, Vector3.UP * 7.0, Vector3.UP * 11.0,
		Vector3.UP * 15.0, Vector3.UP * 19.0, Vector3.UP * 24.0, Vector3.UP * 29.0,
	]
	var wl := _map_water_level()
	for spec in specs:
		var pos: Vector3 = spec.get("pos", Vector3.ZERO)
		var dir: Vector3 = spec.get("dir", Vector3.FORWARD)
		var radius: float = float(spec.get("size", 3.5)) * 0.7 + 0.8
		if _freestyle_gate_clear(pos, radius, dir):
			continue
		for mv in moves:
			var cand := pos + mv
			var gy := _freestyle_ground_height(cand.x, cand.z)
			var base_y := maxf(gy, wl) if (frontline_map == "wetlands" \
					or frontline_map == "uman" or frontline_map == "promzona_plavni") else gy
			var agl := cand.y - base_y
			if agl < 2.8 or agl > 52.0:
				continue
			if _freestyle_gate_clear(cand, radius, dir):
				spec["pos"] = cand
				spec["ground_y"] = gy
				break
	# Second pass: verify each consecutive flight corridor [i -> i+1] is clear of trees,
	# hills or ruins, lifting obstructed waypoints upward gently along the leg.
	for i in range(specs.size() - 1):
		var p0: Vector3 = specs[i]["pos"]
		var p1: Vector3 = specs[i + 1]["pos"]
		for lift_try in range(4):
			var leg_blocked := false
			for frac in [0.25, 0.50, 0.75]:
				var pt := p0.lerp(p1, float(frac))
				if not _freestyle_gate_clear(pt, 2.2):
					leg_blocked = true
					break
			if not leg_blocked:
				break
			p1.y += 3.5
			var gy1 := _freestyle_ground_height(p1.x, p1.z)
			if p1.y - gy1 <= 52.0 and _freestyle_gate_clear(p1, 2.6):
				specs[i + 1]["pos"] = p1
			else:
				break
	# Refresh smoothed tangents after any nudges so every gate faces cleanly into the next leg.
	var total := specs.size()
	for i in range(total):
		var cur: Vector3 = specs[i]["pos"]
		var prev: Vector3 = specs[(i - 1 + total) % total]["pos"]
		var nxt: Vector3 = specs[(i + 1) % total]["pos"]
		var dir: Vector3
		if i == 0:
			dir = nxt - cur
		elif i == total - 1:
			dir = cur - prev
		else:
			dir = (nxt - cur).normalized() + (cur - prev).normalized()
		if dir.length_squared() < 0.0001:
			dir = Vector3.FORWARD
		specs[i]["dir"] = dir.normalized()

	var aerial_cycle := [
		FreestyleCourseScript.SHAPE_SQUARE,
		FreestyleCourseScript.SHAPE_DIAMOND,
		FreestyleCourseScript.SHAPE_HEXAGON,
	]
	for i in range(total):
		var sp: Dictionary = specs[i]
		var pos: Vector3 = sp["pos"]
		var sz := float(sp.get("size", 4.6))
		var gy := _freestyle_ground_height(pos.x, pos.z)
		var fdir: Vector3 = sp["dir"]
		var flat_dir := Vector3(fdir.x, 0.0, fdir.z)
		if flat_dir.length_squared() < 0.0001:
			flat_dir = Vector3.FORWARD
		var right_axis := Basis.looking_at(flat_dir.normalized(), Vector3.UP).x
		var leg_r := sz * 0.92
		var lp := pos - right_axis * leg_r
		var rp := pos + right_axis * leg_r
		var lgy := _freestyle_ground_height(lp.x, lp.z)
		var rgy := _freestyle_ground_height(rp.x, rp.z)
		var over_water := false
		if frontline_map == "uman" and has_method("_uman_is_water"):
			over_water = bool(call("_uman_is_water", pos)) \
					or bool(call("_uman_is_water", lp)) \
					or bool(call("_uman_is_water", rp))
		elif wl > -50.0:
			over_water = (gy <= wl + 0.15) or (lgy <= wl + 0.15) or (rgy <= wl + 0.15)
		sp["ground_y"] = gy
		sp["left_ground_y"] = lgy
		sp["right_ground_y"] = rgy
		sp["over_water"] = over_water
		if int(sp.get("shape", FreestyleCourseScript.SHAPE_ARCH)) == FreestyleCourseScript.SHAPE_ARCH:
			var lowest_gy := minf(gy, minf(lgy, rgy))
			var agl := pos.y - lowest_gy
			if over_water or agl < 1.2 \
					or agl > sz * FreestyleCourseScript.ARCH_MAX_AGL_MULT \
					or absf(lgy - rgy) > FreestyleCourseScript.ARCH_MAX_SLOPE_DIFF:
				sp["shape"] = aerial_cycle[i % aerial_cycle.size()]


## Freestyle courses live in real openings: hall windows/doors, hangar arches,
## landmark facades, or a tight scenery loop.  Returns false when a map has no
## authored layout, so the generic safe-course builder can still take over.
func _build_freestyle_ring_positions() -> bool:
	var ground_fn := Callable(self, "_freestyle_ground_height")
	var specs: Array[Dictionary] = []
	var map := frontline_map
	if has_method("_authored_freestyle_waypoints"):
		var authored: Array = call("_authored_freestyle_waypoints")
		if authored.size() >= 8:
			specs = FreestyleCourseScript.loop_waypoints(authored, ground_fn)
	if specs.is_empty():
		if map == "uman":
			specs = FreestyleCourseScript.loop_waypoints(
					FreestyleCourseScript.UMAN_WAYPOINTS, ground_fn)
		elif map == "promzona_plavni":
			specs = FreestyleCourseScript.hall_waypoints(map, ground_fn)
		elif map == "airport" or not FrontlineTerrainScript.HALL_SITES.get(map, {}).is_empty():
			if map == "airport":
				var landmarks: Array = []
				for node in find_children("AirportLandmark_*", "Node3D", true, false):
					landmarks.append((node as Node3D).global_position)
				specs = FreestyleCourseScript.airport_waypoints(landmarks, ground_fn)
			else:
				specs = FreestyleCourseScript.hall_waypoints(map, ground_fn)
		else:
			# Valley / legacy: weave between the industrial props instead of the
			# old high-altitude donut course.
			var loop: Array = []
			for i in range(24):
				var a := TAU * float(i) / 24.0
				var r := 78.0 + 14.0 * sin(a * 3.0 + 0.4)
				loop.append(Vector3(cos(a) * r, 0.0, sin(a) * r * 0.88))
			specs = FreestyleCourseScript.loop_waypoints(loop, ground_fn)
	# Pull any gate away from dynamic props, trees, cranes or walls across every map.
	_freestyle_clear_gate_positions(specs)
	if specs.size() < FreestyleCourseScript.expected_ring_count(map):
		return false
	_sweep_trees_near_freestyle_gates(specs)
	_freestyle_ring_specs = specs
	for spec in specs:
		_training_ring_positions.append(spec["pos"])
	return true


func _sweep_trees_near_freestyle_gates(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var clear_points: Array[Dictionary] = []
	for sp in specs:
		var gpos: Vector3 = sp.get("pos", Vector3.ZERO)
		var gdir: Vector3 = sp.get("dir", Vector3.FORWARD)
		var flat_dir := Vector3(gdir.x, 0.0, gdir.z)
		var fdir := flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
		var r := maxf(8.5, float(sp.get("size", 4.6)) + 4.0)
		clear_points.append({"xz": Vector2(gpos.x, gpos.z), "r": r})
		clear_points.append({"xz": Vector2(gpos.x + fdir.x * 4.5, gpos.z + fdir.z * 4.5), "r": r * 0.85})
		clear_points.append({"xz": Vector2(gpos.x - fdir.x * 4.5, gpos.z - fdir.z * 4.5), "r": r * 0.85})
	var zero_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or not is_instance_valid(cur):
			continue
		if cur is MultiMeshInstance3D:
			var mmi := cur as MultiMeshInstance3D
			var lname := String(mmi.name).to_lower()
			var is_tree_mm := (lname.contains("tree") or lname.contains("oak") \
					or lname.contains("pine") or lname.contains("_trunks") \
					or lname.contains("_leaves") or lname.contains("bush") or lname.contains("shrub")) \
					and not lname.contains("bghorizontreeline") \
					and not lname.contains("grass") and not lname.contains("reed")
			if is_tree_mm and mmi.multimesh != null:
				var mm := mmi.multimesh
				var xform_parent := mmi.global_transform
				for idx in range(mm.instance_count):
					var inst_xf := mm.get_instance_transform(idx)
					if inst_xf.origin.y < -200.0:
						continue
					var wpos := xform_parent * inst_xf.origin
					var p2 := Vector2(wpos.x, wpos.z)
					for cp in clear_points:
						if p2.distance_to(cp["xz"] as Vector2) < float(cp["r"]):
							mm.set_instance_transform(idx, zero_xf)
							break
		elif cur is StaticBody3D:
			var sb := cur as StaticBody3D
			var bname := String(sb.name)
			if bname == "HeroTreeTrunkCol":
				var bpos := Vector2(sb.global_position.x, sb.global_position.z)
				for cp in clear_points:
					if bpos.distance_to(cp["xz"] as Vector2) < float(cp["r"]):
						sb.queue_free()
						break
			elif bname.begins_with("TreeCollision_") or bname.begins_with("AirportTreeCol_"):
				for child in sb.get_children():
					if child is CollisionShape3D and (child as CollisionShape3D).shape is ConcavePolygonShape3D:
						var cs := child as CollisionShape3D
						var cshape := cs.shape as ConcavePolygonShape3D
						var faces := cshape.get_faces()
						var tri_count := faces.size() / 3
						if tri_count <= 0:
							continue
						var kept := PackedVector3Array()
						var bxf := cs.global_transform
						var changed := false
						for ti in range(tri_count):
							var a := bxf * faces[ti * 3]
							var b := bxf * faces[ti * 3 + 1]
							var c := bxf * faces[ti * 3 + 2]
							var ctr := Vector2((a.x + b.x + c.x) / 3.0, (a.z + b.z + c.z) / 3.0)
							var drop_tri := false
							for cp in clear_points:
								if ctr.distance_to(cp["xz"] as Vector2) < float(cp["r"]):
									drop_tri = true
									changed = true
									break
							if not drop_tri:
								kept.append(faces[ti * 3])
								kept.append(faces[ti * 3 + 1])
								kept.append(faces[ti * 3 + 2])
						if changed:
							if kept.is_empty():
								cs.disabled = true
							else:
								cshape.set_faces(kept)
		for ch in cur.get_children():
			stack.append(ch)


func _build_training_ring_positions() -> void:
	_training_ring_positions.clear()
	_freestyle_ring_specs.clear()
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		if _build_freestyle_ring_positions():
			return
	var clearance := BoxShape3D.new()
	# The gate's outer radius is 7.4 m.  This slightly larger envelope gives
	# props, roofs and tree trunks a visible margin rather than merely avoiding
	# the torus centreline.
	clearance.size = Vector3(18.0, 18.0, 18.0)
	var relocated := 0
	var raised := 0
	for i in range(24):
		var placed := false
		var chosen := Vector3.ZERO
		for height_bonus in [0.0, 8.0, 16.0]:
			for attempt in range(17):
				var xz := _training_ring_candidate_xz(i, attempt)
				if not _training_ring_map_clearance(xz.x, xz.y):
					continue
				var ground := _training_ring_ground_height(xz.x, xz.y)
				var altitude := 24.0 + float(i % 6) * 1.4 + float(height_bonus)
				var candidate := Vector3(xz.x, ground + altitude, xz.y)
				if not _training_ring_spacing_ok(candidate) \
						or _training_ring_overlaps_world(candidate, clearance):
					continue
				chosen = candidate
				placed = true
				if attempt > 0:
					relocated += 1
				if altitude > 36.0:
					raised += 1
				break
			if placed:
				break
		if not placed:
			# Go around the obstruction before raising a gate over it.
			chosen = _find_training_ring_fallback(i, clearance)
			placed = true
			if _training_ring_overlaps_world(chosen, clearance):
				push_warning("[TRAINING] no clear gate cell for ring %d; lifting fallback" % (i + 1))
			raised += 1
		_training_ring_positions.append(chosen)
	print("[TRAINING] safe gate course: 24 rings, relocated=", relocated,
			" raised=", raised, " map=", frontline_map if not frontline_map.is_empty() else "valley")


var _next_ring_preview: MeshInstance3D = null
var _active_ring_beacon: MeshInstance3D = null
var _active_ring_beacon_mat: StandardMaterial3D = null
var _next_turn_arrow: Node3D = null
var _ring_clean_streak: int = 0
var _route_refresh_seq: int = 0


func _spawn_training_rings() -> void:
	_rings_total = 0
	for old_ring in _training_rings:
		if is_instance_valid(old_ring):
			old_ring.queue_free()
	_training_rings.clear()
	if _next_ring_preview != null and is_instance_valid(_next_ring_preview):
		_next_ring_preview.queue_free()
	_next_ring_preview = null
	if _active_ring_beacon != null and is_instance_valid(_active_ring_beacon):
		_active_ring_beacon.queue_free()
	_active_ring_beacon = null
	_active_ring_beacon_mat = null
	if _next_turn_arrow != null and is_instance_valid(_next_turn_arrow):
		_next_turn_arrow.queue_free()
	_next_turn_arrow = null
	_ring_clean_streak = 0
	_build_training_ring_positions()
	# The old white GLB gates and the airport's decorative FreestyleGate nodes
	# are removed everywhere in freestyle - they looked like a course but were
	# never checkpoints and competed with the real neon gates.
	_hide_legacy_freestyle_gates()
	for i in range(_training_ring_positions.size()):
		var ring: Area3D
		if i < _freestyle_ring_specs.size():
			ring = FreestyleCourseScript.make_checkpoint(_triggers,
					_freestyle_ring_specs[i], i, _freestyle_ring_specs.size())
		else:
			var pos := _training_ring_position(i)
			var next := _training_ring_position((i + 1) % _training_ring_positions.size())
			var tangent := next - pos
			tangent.y = 0.0
			if tangent.length_squared() < 0.001:
				tangent = Vector3.FORWARD
			tangent = tangent.normalized()
			ring = _make_ring(pos, 6.2, Color(0.20, 0.86, 0.78),
					atan2(tangent.x, tangent.z))
		ring.set_meta("training_ring_index", i)
		# All freestyle arches stay visible so the pilot can see the course;
		# only the active one is monitored / brightly highlighted.
		ring.visible = true
		ring.monitoring = (i == 0)
		ring.body_entered.connect(_on_ring_entered.bind(ring))
		_training_rings.append(ring)
		_rings_total += 1
	_ensure_next_ring_preview()
	_sync_active_training_ring(false)
	call_deferred("_refresh_route_after_physics")
	if _catapult_launch != null and is_instance_valid(_catapult_launch) \
			and _catapult_launch.has_method("recheck_clearance_if_ready"):
		_catapult_launch.call("recheck_clearance_if_ready")


func _ensure_next_ring_preview() -> void:
	if _triggers == null:
		return
	if _active_ring_beacon == null or not is_instance_valid(_active_ring_beacon):
		var beacon := MeshInstance3D.new()
		beacon.name = "ActiveTrainingRingBeacon"
		beacon.mesh = FreestyleCourseScript.build_horizon_halo_mesh(6.2, false)
		var b_mat := StandardMaterial3D.new()
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.albedo_color = Color(FreestyleCourseScript.gate_color(), 0.92)
		b_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		beacon.material_override = b_mat
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_triggers.add_child(beacon)
		_active_ring_beacon = beacon
		_active_ring_beacon_mat = b_mat
	if _next_ring_preview != null and is_instance_valid(_next_ring_preview):
		return
	var preview := MeshInstance3D.new()
	preview.name = "NextTrainingRingPreview"
	var torus := TorusMesh.new()
	torus.inner_radius = 5.4
	torus.outer_radius = 5.85
	torus.rings = 24
	torus.ring_segments = 8
	preview.mesh = torus
	preview.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.14, 0.42)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	preview.material_override = mat
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_triggers.add_child(preview)
	_next_ring_preview = preview
	if _next_turn_arrow == null or not is_instance_valid(_next_turn_arrow):
		var arrow_root := Node3D.new()
		arrow_root.name = "NextTurnChevron"
		var arrow_mat := StandardMaterial3D.new()
		arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arrow_mat.albedo_color = Color(1.0, 0.86, 0.25, 0.72)
		arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# 4 glowing trajectory guide dashes leading from the active gate toward the next gate
		for di in range(4):
			var dash := Node3D.new()
			dash.name = "GuideDash_%d" % di
			for side_s in [-1.0, 1.0]:
				var wing := MeshInstance3D.new()
				var w_box := BoxMesh.new()
				w_box.size = Vector3(0.24, 0.24, 1.9)
				wing.mesh = w_box
				wing.position = Vector3(float(side_s) * 0.52, 0.0, 0.0)
				wing.rotation.y = float(side_s) * deg_to_rad(36.0)
				wing.material_override = arrow_mat
				wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				dash.add_child(wing)
			arrow_root.add_child(dash)
		_triggers.add_child(arrow_root)
		_next_turn_arrow = arrow_root


func _sync_active_training_ring(animate_pop: bool = false) -> void:
	for i in range(_training_rings.size()):
		var r := _training_rings[i]
		if r == null or not is_instance_valid(r):
			continue
		var is_active := (i == _rings_passed and _rings_passed < _rings_total)
		r.visible = true
		var label := r.get_node_or_null("GateNumber") as Label3D
		if label != null:
			var show_lbl := (_rings_passed < _rings_total) and (
					(i >= _rings_passed and i <= _rings_passed + 2) or i == _rings_total - 1)
			label.visible = show_lbl
			if not is_active:
				label.scale = Vector3.ONE
				if i == _rings_total - 1:
					label.modulate = Color(0.32, 0.96, 1.0, 0.95)
				else:
					label.modulate = Color(1.0, 0.86, 0.45, 0.88)
		r.set_deferred("monitoring", is_active)
		if is_active:
			if animate_pop and is_inside_tree():
				r.scale = Vector3.ONE * 0.42
				var tw := create_tween()
				tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(r, "scale", Vector3.ONE, 0.22)
			else:
				r.scale = Vector3.ONE
	if _rings_passed == 0 and not animate_pop and _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("clear_cache")
	_ensure_next_ring_preview()
	_update_course_route_guide()
	if _active_ring_beacon != null and is_instance_valid(_active_ring_beacon):
		_active_ring_beacon.visible = false
	if _next_ring_preview != null and is_instance_valid(_next_ring_preview):
		var next_idx := _rings_passed + 1
		if next_idx < _training_rings.size() and _rings_passed < _rings_total:
			var nr := _training_rings[next_idx]
			if nr != null and is_instance_valid(nr):
				_next_ring_preview.visible = _freestyle_ring_specs.is_empty()
				var next_radius := float(nr.get_meta("ring_radius", 6.2))
				_next_ring_preview.scale = Vector3.ONE * clampf(next_radius / 6.2, 0.32, 1.6)
				_next_ring_preview.global_position = nr.global_position
				_next_ring_preview.global_transform = Transform3D(
						nr.global_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, PI * 0.5),
						nr.global_position)
			else:
				_next_ring_preview.visible = false
		else:
			_next_ring_preview.visible = false
		if _next_turn_arrow != null and is_instance_valid(_next_turn_arrow):
			_next_turn_arrow.visible = false


func _refresh_route_after_physics() -> void:
	_route_refresh_seq += 1
	var seq := _route_refresh_seq
	for _i in range(2):
		if not is_inside_tree():
			return
		await get_tree().physics_frame
		if seq != _route_refresh_seq or not is_inside_tree():
			return
	if _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("clear_cache")
	_update_course_route_guide()


func _update_course_route_guide() -> void:
	if _triggers == null or not is_inside_tree():
		return
	if _training_rings.is_empty() or _rings_passed >= _training_rings.size():
		if _route_guide != null and is_instance_valid(_route_guide):
			_route_guide.visible = false
		return
	if _route_guide == null or not is_instance_valid(_route_guide):
		_route_guide = CourseRouteGuideScript.new()
		_triggers.add_child(_route_guide)
	_route_guide.visible = true
	var gates: Array[Dictionary] = []
	var exclude_rids: Array[RID] = []
	var d := get_node_or_null("Drone") as Node3D
	if d is CollisionObject3D:
		exclude_rids.append((d as CollisionObject3D).get_rid())
	for i in range(_training_rings.size()):
		var ring := _training_rings[i]
		if ring == null or not is_instance_valid(ring):
			continue
		exclude_rids.append(ring.get_rid())
		var fwd := -ring.global_transform.basis.z.normalized()
		if i + 1 < _training_rings.size() and is_instance_valid(_training_rings[i + 1]):
			var to_nxt := _training_rings[i + 1].global_position - ring.global_position
			if to_nxt.length_squared() > 0.25 and fwd.dot(to_nxt) < 0.0:
				fwd = -fwd
		gates.append({
			"pos": ring.global_position,
			"dir": fwd,
			"radius": float(ring.get_meta("ring_radius", 5.0)),
		})
	var respawn := get_node_or_null("Respawn") as Node3D
	var origin_pt: Vector3 = d.global_position if d != null else (respawn.global_position if respawn != null else Vector3.INF)
	var space := get_world_3d().direct_space_state if get_world_3d() != null else null
	if space != null:
		_route_guide.call("update_route", gates, _rings_passed, space, exclude_rids, origin_pt,
				frontline_map, _map_water_level())


func _spawn_ring_pass_effect(ring_xf: Transform3D) -> void:
	if _triggers == null or not is_inside_tree():
		return
	var fx := MeshInstance3D.new()
	fx.name = "RingPassBurst"
	var burst_radius := 6.2
	if _rings_passed > 0 and _rings_passed <= _training_rings.size():
		var passed_ring := _training_rings[_rings_passed - 1]
		if passed_ring != null and is_instance_valid(passed_ring):
			burst_radius = float(passed_ring.get_meta("ring_radius", 6.2))
	var torus := TorusMesh.new()
	torus.inner_radius = burst_radius
	torus.outer_radius = burst_radius + 1.0
	torus.rings = 24
	torus.ring_segments = 8
	fx.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 1.0, 0.88, 0.88)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fx.material_override = mat
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_triggers.add_child(fx)
	fx.global_position = ring_xf.origin
	fx.global_rotation = Vector3(PI * 0.5, ring_xf.basis.get_euler().y, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(fx, "scale", Vector3.ONE * 1.48, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(fx.queue_free)


func _on_ring_entered(body: Node3D, ring: Area3D) -> void:
	if not (body is Drone) or not ring.visible:
		return
	# The highlighted gate is the active checkpoint.  Touching a later marker
	# cannot skip the course or inflate the training score.
	if _rings_passed >= _training_rings.size() \
			or _training_rings[_rings_passed] != ring:
		return
	var passed_xf := ring.global_transform
	_rings_passed += 1
	_ring_clean_streak += 1
	_score += 50 + mini(_ring_clean_streak, 10) * 10
	if _ghost_racing != null and is_instance_valid(_ghost_racing) and _ghost_racing.has_method("report_gate_split"):
		_ghost_racing.call("report_gate_split", _rings_passed, _rings_total, _mission_time)
	if _mp_bridge != null and is_instance_valid(_mp_bridge) and _mp_bridge.has_method("report_race_gate"):
		_mp_bridge.call("report_race_gate", _rings_passed, 1, _mission_time)
	_spawn_ring_pass_effect(passed_xf)
	if Audio != null and Audio.has_method("play_gate_pass"):
		Audio.call("play_gate_pass", 0.0,
				clampf(1.0 + float(mini(_ring_clean_streak - 1, 8)) * 0.025, 1.0, 1.20))
	Haptics.trigger_ui_tap()
	_sync_active_training_ring(true)
	_set_flash("%s %d/%d · %.1fs · ×%d" % [
		_txt("Ворота", "Gate"), _rings_passed, _rings_total, _mission_time, _ring_clean_streak])
	if _rings_passed >= _rings_total:
		_freestyle_ghost_saved_once = true
		_save_training_ghost()
		if _ghost_racing != null and is_instance_valid(_ghost_racing) and not _ghost_record_samples.is_empty():
			_ghost_racing.call("record_finished_run", _ghost_record_samples, _mission_time, _score)
		var done_title := _txt("БОЙОВЕ ТРЕНУВАННЯ ЗАВЕРШЕНО", "COMBAT TRAINING COMPLETE") \
				if Global.combat_training else _txt("ФРІСТАЙЛ ЗАВЕРШЕНО", "FREESTYLE COMPLETE")
		_finish_mission(done_title)


## Training UX: pulse the active gate, cue the on-deck gate, and dim passed gates.
func _update_training_ring_highlight(delta: float) -> void:
	if _training_rings.is_empty():
		return
	_ring_pulse += delta * 7.2
	var blink := 0.5 + 0.5 * sin(_ring_pulse)
	var next_idx := mini(_rings_passed, _training_rings.size() - 1)
	var course_live := _rings_passed < _rings_total
	for i in range(_training_rings.size()):
		var ring := _training_rings[i]
		if ring == null or not is_instance_valid(ring):
			continue
		var frame_mat: StandardMaterial3D = null
		var glow_mat: StandardMaterial3D = null
		if ring.has_meta("ring_frame_mat"):
			frame_mat = ring.get_meta("ring_frame_mat") as StandardMaterial3D
		elif ring.has_meta("ring_material"):
			frame_mat = ring.get_meta("ring_material") as StandardMaterial3D
		if ring.has_meta("ring_glow_mat"):
			glow_mat = ring.get_meta("ring_glow_mat") as StandardMaterial3D
		if frame_mat != null:
			var blink_state := 2
			var lbl := ring.get_node_or_null("GateNumber") as Label3D
			if course_live and i == next_idx and ring.visible:
				blink_state = 0
				if lbl != null:
					lbl.scale = Vector3.ONE * lerpf(0.95, 1.18, blink)
					lbl.modulate = Color(FreestyleCourseScript.gate_color().lightened(0.38), 0.94).lerp(Color(1.0, 0.98, 0.99, 1.0), blink)
			else:
				if course_live and i == next_idx + 1 and ring.visible:
					blink_state = 1
				elif i < _rings_passed:
					blink_state = 3
				if lbl != null:
					lbl.scale = Vector3.ONE
					lbl.modulate = Color(0.55, 0.90, 0.60, 0.45) if i < _rings_passed else Color(1.0, 0.97, 0.82, 0.90)
			FreestyleCourseScript.apply_gate_blink(frame_mat, glow_mat, _ring_pulse, blink_state, i)
	if _active_ring_beacon != null and is_instance_valid(_active_ring_beacon) and _active_ring_beacon.visible:
		var base_s := float(_active_ring_beacon.get_meta("base_scale", 1.0))
		_active_ring_beacon.scale = Vector3.ONE * (base_s * lerpf(0.98, 1.05, blink))
		if _active_ring_beacon_mat != null:
			_active_ring_beacon_mat.albedo_color = Color(FreestyleCourseScript.gate_color(), 0.14).lerp(
					Color(FreestyleCourseScript.gate_color().lightened(0.5), 0.94), blink)
	if _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("set_pulse", blink)


func _checkpoint_visual(cp: Area3D) -> MeshInstance3D:
	for child in cp.get_children():
		if child is MeshInstance3D:
			return child
	return null


func _ghost_replay_file() -> String:
	var key := frontline_map if not frontline_map.is_empty() else "valley"
	if _is_mobile_runtime() and Global.difficulty != Global.Difficulty.ACE:
		key += "_d%d" % Global.difficulty
	return "user://ghost_training_%s.rpl" % key


func _setup_training_ghost() -> void:
	if Global.play_mode != Global.PlayMode.TRAINING or Global.combat_training:
		return
	_ghost_record_samples.clear()
	_ghost_record_timer = 0.0
	_ghost_play_timer = 0.0
	var path := _ghost_replay_file()
	if not FileAccess.file_exists(path):
		return
	var g := GhostScript.new()
	g.name = "TrainingGhost"
	g.type = GhostScript.Type.PREVIOUS
	g.replay_path = path
	g.manual_step = true
	add_child(g)
	var f := FileAccess.open(path, FileAccess.READ)
	if f != null:
		var samples: Array = []
		var model_path := ""
		while not f.eof_reached():
			var line := f.get_line().strip_edges()
			if line.is_empty():
				continue
			if line.begins_with("MODEL:"):
				model_path = line.substr(6)
			elif line.begins_with("GATES:") or line.begins_with("TIME:"):
				continue
			else:
				var parts := line.split(",")
				if parts.size() >= 12:
					var sample: Array = []
					sample.resize(parts.size())
					for pi in range(parts.size()):
						sample[pi] = float(parts[pi])
					samples.append(sample)
		f.close()
		if not samples.is_empty():
			g.set_samples(samples, model_path)
			_ghost_node = g
			if _mission_started:
				g.start_replay()
			else:
				g.stop_replay()


func _update_training_ghost(delta: float) -> void:
	if Global.play_mode != Global.PlayMode.TRAINING or Global.combat_training \
			or not _mission_started or _mission_finished:
		return
	var drone := get_node_or_null("Drone") as Node3D
	if drone != null and _ghost_record_samples.size() < 7200:
		_ghost_record_timer += delta
		if _ghost_record_timer >= 0.05:
			_ghost_record_timer = 0.0
			var t := drone.global_transform
			_ghost_record_samples.append([
				t.basis.x.x, t.basis.x.y, t.basis.x.z,
				t.basis.y.x, t.basis.y.y, t.basis.y.z,
				t.basis.z.x, t.basis.z.y, t.basis.z.z,
				t.origin.x, t.origin.y, t.origin.z,
			])
	if _ghost_node != null and is_instance_valid(_ghost_node) and _ghost_node.state == GhostScript.State.PLAYING \
			and not _ghost_node.replay.is_empty():
		_ghost_play_timer += delta
		while _ghost_play_timer >= 0.05:
			_ghost_play_timer -= 0.05
			_ghost_node.frame = (_ghost_node.frame + 1) % _ghost_node.replay.size()
		_ghost_node.update_transform(clampf(_ghost_play_timer / 0.05, 0.0, 1.0))


func _read_ghost_header(path: String) -> Dictionary:
	var info := {"gates": 0, "time": 0.0, "has_samples": false}
	if not FileAccess.file_exists(path):
		return info
	var rf := FileAccess.open(path, FileAccess.READ)
	if rf == null:
		return info
	while not rf.eof_reached():
		var line := rf.get_line().strip_edges()
		if line.begins_with("GATES:"):
			info["gates"] = int(line.substr(6))
		elif line.begins_with("TIME:"):
			info["time"] = float(line.substr(5))
		elif not line.is_empty() and not line.begins_with("MODEL:"):
			info["has_samples"] = true
			break
	rf.close()
	return info


func _save_training_ghost() -> void:
	if Global.play_mode != Global.PlayMode.TRAINING or Global.combat_training \
			or _ghost_record_samples.is_empty():
		return
	var path := _ghost_replay_file()
	var prev := _read_ghost_header(path)
	if bool(prev["has_samples"]):
		var prev_gates := int(prev["gates"])
		var prev_time := float(prev["time"])
		if _rings_passed < prev_gates:
			return
		if _rings_passed == prev_gates and prev_time > 0.0 \
				and (_mission_time <= 0.0 or _mission_time >= prev_time):
			return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	var model_path := str(DroneCatalog.call("_model_path", Global.drone_preset))
	if not model_path.is_empty():
		f.store_line("MODEL:%s" % model_path)
	f.store_line("GATES:%d" % _rings_passed)
	f.store_line("TIME:%.3f" % _mission_time)
	for sample in _ghost_record_samples:
		var vals: Array = sample
		var strs: PackedStringArray = []
		for v in vals:
			strs.append("%.4f" % float(v))
		f.store_line(",".join(strs))
	f.close()


# ------------------------------------------------------------------ vehicles
func _spread_away_from_existing(pos: Vector2, min_inf_dist: float,
		min_veh_dist: float, min_aa_dist: float, bound: float) -> Vector2:
	var is_clear := func(cand: Vector2) -> bool:
		if min_inf_dist > 0.0:
			var d2 := min_inf_dist * min_inf_dist
			for u in _infantry_units:
				if u != null and is_instance_valid(u) and not (u.get("is_destroyed") == true):
					var up := Vector2(u.global_position.x, u.global_position.z)
					if cand.distance_squared_to(up) < d2:
						return false
		if min_veh_dist > 0.0:
			var vd2 := min_veh_dist * min_veh_dist
			for v in _vehicles:
				if v != null and is_instance_valid(v) and not (v.get("is_destroyed") == true):
					var vk := int(v.kind)
					if vk == Vehicle.Kind.HELI or vk == Vehicle.Kind.SHAHED:
						continue
					var vp := Vector2(v.global_position.x, v.global_position.z)
					if cand.distance_squared_to(vp) < vd2:
						return false
		if min_aa_dist > 0.0:
			var ad2 := min_aa_dist * min_aa_dist
			for g in _aa_guns:
				if g != null and is_instance_valid(g) and not (g.get("is_destroyed") == true):
					var gp := Vector2(g.global_position.x, g.global_position.z)
					if cand.distance_squared_to(gp) < ad2:
						return false
		return true
	if is_clear.call(pos):
		return pos
	var base_r := maxf(maxf(min_inf_dist, min_veh_dist), min_aa_dist)
	var seed_ang := fmod(float(_infantry_units.size() * 7 + _vehicles.size() * 13 + _aa_guns.size() * 19) * 0.6180339, 1.0) * TAU
	for ring in range(1, 5):
		var r := base_r * (0.75 + 0.55 * float(ring))
		for step in range(12):
			var ang := seed_ang + TAU * float(step) / 12.0
			var cand := Vector2(
				clampf(pos.x + cos(ang) * r, -bound, bound),
				clampf(pos.y + sin(ang) * r, -bound, bound)
			)
			if not frontline_map.is_empty() and not _is_ground_spot_clear(cand.x, cand.y):
				continue
			if not _is_safe_enemy_xz(cand, 95.0, bound, false):
				continue
			if is_clear.call(cand):
				return cand
	return pos


## Only at spawn. The authored footprint tables miss some scaled roofs,
## and separation offsets can push a previously valid waypoint into a wall.
func _open_vehicle_start(hint: Vector3, check_units: bool = true) -> Vector3:
	var space := get_world_3d().direct_space_state
	if space == null:
		return hint
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1)
	var sky_offsets := [
		Vector3.ZERO,
		Vector3(3.8, 0.0, 0.0), Vector3(-3.8, 0.0, 0.0),
		Vector3(0.0, 0.0, 3.8), Vector3(0.0, 0.0, -3.8),
	]
	var max_bound := MAP_GROUND_SAFE - 14.0
	for i in 120:
		var angle := float(i) * 2.399963
		var rad := 0.0 if i == 0 else (3.5 + float(i) * 1.65)
		var p := hint + Vector3(cos(angle), 0.0, sin(angle)) * rad
		if absf(p.x) > max_bound or absf(p.z) > max_bound:
			continue
		if not _is_ground_spot_clear(p.x, p.z):
			continue
		if _in_building_footprint(p.x, p.z, 5.5):
			continue
		if check_units:
			var too_close := false
			for inf in _infantry_units:
				if is_instance_valid(inf) and Vector2(inf.global_position.x - p.x, inf.global_position.z - p.z).length_squared() < 169.0:
					too_close = true
					break
			if too_close:
				continue
			for v in _vehicles:
				if is_instance_valid(v) and int(v.kind) != Vehicle.Kind.HELI and int(v.kind) != Vehicle.Kind.SHAHED:
					if Vector2(v.global_position.x - p.x, v.global_position.z - p.z).length_squared() < 324.0:
						too_close = true
						break
			if too_close:
				continue
		var ground := Vector3(p.x, _find_ground_y(p.x, p.z), p.z)
		if not GroundRoutePlanner.is_point_clear(self, ground, 4.8):
			continue
		# Ensure the vehicle has open exit corridors in at least 4 compass directions
		# so it never spawns boxed into an alley between two buildings.
		var clear_exits := 0
		for ei in range(8):
			var ea := TAU * float(ei) / 8.0
			var ep := ground + Vector3(cos(ea) * 8.5, 0.0, sin(ea) * 8.5)
			if GroundRoutePlanner.is_point_clear(self, ep, 4.0):
				clear_exits += 1
		if clear_exits < 4:
			continue
		var sky_clear := true
		for off in sky_offsets:
			ray.from = ground + off + Vector3.UP * 140.0
			ray.to = ground + off + Vector3.UP * 0.75
			if not space.intersect_ray(ray).is_empty():
				sky_clear = false
				break
		if sky_clear:
			return Vector3(p.x, ground.y, p.z)
	push_warning("No clear vehicle approach near %s" % hint)
	return hint


func _open_aa_start(hint: Vector3) -> Vector3:
	if frontline_map not in ["airport", "ruins", "lis_forest_freestyle"]:
		return hint
	var space := get_world_3d().direct_space_state
	if space == null:
		return hint
	var hull := CylinderShape3D.new()
	hull.radius = 3.2
	hull.height = 2.6
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = hull
	clearance.collision_mask = 1
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1)
	var sky_offsets := [
		Vector3.ZERO,
		Vector3(3.2, 0.0, 0.0), Vector3(-3.2, 0.0, 0.0),
		Vector3(0.0, 0.0, 3.2), Vector3(0.0, 0.0, -3.2),
	]
	for i in 80:
		var angle := float(i) * 2.399963
		var p := hint + Vector3(cos(angle), 0.0, sin(angle)) * (0.0 if i == 0 else (3.0 + float(i) * 1.2))
		if absf(p.x) > MAP_GROUND_SAFE - 14.0 or absf(p.z) > MAP_GROUND_SAFE - 14.0:
			continue
		if not _is_ground_spot_clear(p.x, p.z):
			continue
		var ground := Vector3(p.x, _find_ground_y(p.x, p.z), p.z)
		clearance.transform.origin = ground + Vector3.UP * 1.85
		if not space.intersect_shape(clearance, 1).is_empty():
			continue
		var sky_clear := true
		for off in sky_offsets:
			ray.from = ground + off + Vector3.UP * 140.0
			ray.to = ground + off + Vector3.UP * 0.65
			if not space.intersect_ray(ray).is_empty():
				sky_clear = false
				break
		if sky_clear:
			return Vector3(p.x, ground.y, p.z)
	return hint


func _add_vehicle(kind: int, waypoints: Array, speed: float, hostile: bool,
		track: bool, height: float = 0.0, is_mission_target: bool = true,
		variant: String = "") -> Vehicle:
	var is_air := (kind == Vehicle.Kind.HELI or kind == Vehicle.Kind.SHAHED)
	if not waypoints.is_empty():
		var shifted: Array = []
		for wp in waypoints:
			var v: Vector3 = wp as Vector3
			if _offset_targets:
				v += _mission_offset
			v = _clamp_air_vec3(v) if is_air else _clamp_ground_vec3(v)
			# Never route ground armour through water: clamp into dry arena cells.
			if not is_air and not frontline_map.is_empty() \
					and not _is_ground_spot_clear(v.x, v.z):
				var dry := _find_dry_spot(v.x, v.z)
				v.x = dry.x
				v.z = dry.y
			shifted.append(v)
		if not is_air and not frontline_map.is_empty():
			shifted = _sanitize_ground_waypoints(shifted, true)
		if hostile and not shifted.is_empty():
			var min_dist := MIN_ENEMY_SPAWN_DIST_AIR if is_air else MIN_ENEMY_SPAWN_DIST_GROUND
			var bound := maxf(MAP_AIR_SAFE, Vehicle.VEHICLE_AIR_BOUND) if is_air else MAP_GROUND_SAFE
			var sp := _player_spawn_xz()
			var best_idx := 0
			var best_d := -1.0
			for wi in range(shifted.size()):
				var wpv: Vector3 = shifted[wi]
				var d_xz := Vector2(wpv.x, wpv.z).distance_to(sp)
				if d_xz > best_d:
					best_d = d_xz
					best_idx = wi
			if best_idx > 0:
				var rotated: Array = []
				for wi in range(shifted.size()):
					rotated.append(shifted[(best_idx + wi) % shifted.size()])
				shifted = rotated
			var first_wp: Vector3 = shifted[0]
			if Vector2(first_wp.x, first_wp.z).distance_to(sp) < min_dist:
				var safe_xz := _ensure_enemy_xz_clearance(
						Vector2(first_wp.x, first_wp.z), min_dist, bound, is_air)
				shifted[0] = Vector3(safe_xz.x, first_wp.y, safe_xz.y)
			if not is_air and not shifted.is_empty():
				var wp0: Vector3 = shifted[0]
				var spread_xz := _spread_away_from_existing(
					Vector2(wp0.x, wp0.z), 14.0, 28.0, 18.0, MAP_GROUND_SAFE - 14.0)
				var delta_xz := Vector3(spread_xz.x - wp0.x, 0.0, spread_xz.y - wp0.z)
				if delta_xz.length_squared() > 1.0:
					for wi in range(shifted.size()):
						shifted[wi] = _clamp_ground_vec3((shifted[wi] as Vector3) + delta_xz)
			if not is_air and frontline_map in ["airport", "ruins", "lis_forest_freestyle"]:
				for wi in range(shifted.size()):
					shifted[wi] = _open_vehicle_start(shifted[wi] as Vector3, wi == 0)
			if not is_air and not frontline_map.is_empty():
				shifted = _sanitize_ground_waypoints(shifted, true)
		elif not is_air and frontline_map in ["airport", "ruins", "lis_forest_freestyle"] and not shifted.is_empty():
			for wi in range(shifted.size()):
				shifted[wi] = _open_vehicle_start(shifted[wi] as Vector3, wi == 0)
			shifted = _sanitize_ground_waypoints(shifted, true)
		if not is_air and shifted.size() == 2:
			var a2: Vector3 = shifted[0]
			var b2: Vector3 = shifted[1]
			var span2 := Vector2(b2.x - a2.x, b2.z - a2.z)
			if span2.length() < 32.0:
				var dir2 := span2.normalized() if span2.length_squared() > 0.01 else Vector2(1.0, 0.0)
				var ext := a2 + Vector3(dir2.x * 55.0, 0.0, dir2.y * 55.0)
				ext = _clamp_ground_vec3(ext)
				if frontline_map in ["airport", "ruins", "lis_forest_freestyle"]:
					ext = _open_vehicle_start(ext, false)
				shifted[1] = ext
		waypoints = shifted
	var vehicle := VEHICLE.new()
	vehicle.kind = kind
	vehicle.variant = variant
	vehicle.move_speed = speed
	vehicle.hostile = hostile
	vehicle.track_drone = track
	if kind == Vehicle.Kind.TANK:
		# Slow armour weaves across the field, then halts to mask itself.
		vehicle.meander_amplitude = 0.16
		vehicle.halt_interval = 16.0
		vehicle.halt_duration = 4.5
	elif kind == Vehicle.Kind.APC or kind == Vehicle.Kind.BMP:
		# Light armour is fast and agile: it jinks much more than a tank.
		vehicle.meander_amplitude = 0.22
	if height > 0.0:
		vehicle.cruise_height = height
	add_child(vehicle)
	var first: Vector3 = waypoints[0]
	var gy := _find_ground_y(first.x, first.z)
	var y := gy + (height if height > 0.0 else 0.1)
	vehicle.global_position = Vector3(first.x, y, first.z)
	vehicle.set_waypoints(waypoints)
	_register_objective(vehicle, is_mission_target, variant == "cruise_missile")
	vehicle.destroyed.connect(_on_vehicle_destroyed.bind(kind, vehicle))
	_vehicles.append(vehicle)
	return vehicle


func _can_trigger_kill_cam() -> bool:
	# Kill-cam hit replay disabled.
	return false
	if _kill_cam == null or not is_instance_valid(_kill_cam) or _kill_cam.is_active():
		return false
	if (OS.has_environment("DRONE_FULLTEST") or OS.has_environment("DRONE_AUTOTEST") \
			or OS.has_environment("DRONE_RETRY_TEST")) and not OS.has_environment("DRONE_KILLCAM_TEST"):
		return false
	if DisplayServer.get_name() == "headless" and not OS.has_environment("DRONE_KILLCAM_TEST"):
		return false
	return true


func _maybe_trigger_kill_cam(impact_pos: Vector3, is_key_target: bool) -> bool:
	# Kill-cam hit replay disabled.
	return false
	if not is_key_target or _kill_cam == null or not is_instance_valid(_kill_cam):
		return false
	if _kill_cam.is_active():
		return false
	var now_ms := Time.get_ticks_msec()
	if _kill_cam_triggered and (now_ms - _kill_cam_last_ms) < 450:
		return false
	if (OS.has_environment("DRONE_FULLTEST") or OS.has_environment("DRONE_AUTOTEST") \
			or OS.has_environment("DRONE_RETRY_TEST")) and not OS.has_environment("DRONE_KILLCAM_TEST"):
		return false
	if DisplayServer.get_name() == "headless" and not OS.has_environment("DRONE_KILLCAM_TEST"):
		return false
	var drone := get_node_or_null("Drone") as Node3D
	var drone_pos := drone.global_position if drone != null else impact_pos + Vector3(0.0, 20.0, 45.0)
	var prev_cam := camera if camera != null else get_node_or_null("Drone/FPVCamera") as Camera3D
	_kill_cam_triggered = true
	_kill_cam_last_ms = now_ms
	var ok: bool = _kill_cam.trigger(self, impact_pos, drone_pos, prev_cam, Callable(self, "_on_kill_cam_finished"))
	if not ok:
		_kill_cam_triggered = false
	else:
		if _kamikaze_respawn_timer != null and is_instance_valid(_kamikaze_respawn_timer) \
				and not _kamikaze_respawn_timer.is_stopped():
			_kamikaze_respawn_timer.stop()
			_pending_kamikaze_respawn = true
		if _airframe_fail_timer != null and is_instance_valid(_airframe_fail_timer) \
				and not _airframe_fail_timer.is_stopped():
			_airframe_fail_timer.stop()
			_pending_airframe_fail = true
		var live_drone := get_node_or_null("Drone") as Drone
		if live_drone != null and is_instance_valid(live_drone) and live_drone.visible and not live_drone.freeze:
			live_drone.linear_velocity = Vector3.ZERO
			live_drone.angular_velocity = Vector3.ZERO
			live_drone.set_deferred("freeze", true)
			_kill_cam_paused_drone = true
		if _touch_controls != null and is_instance_valid(_touch_controls) \
				and _touch_controls.has_method("_reset_sticks"):
			_touch_controls.call("_reset_sticks")
	return ok


func _on_kill_cam_finished() -> void:
	_kill_cam_triggered = false
	if not is_inside_tree():
		return
	var had_paused_drone := _kill_cam_paused_drone
	_kill_cam_paused_drone = false
	if _pending_combat_complete:
		_pending_combat_complete = false
		_pending_airframe_fail = false
		_pending_kamikaze_respawn = false
		_pending_post_drop_rearm = false
		_check_combat_mission_complete()
		return
	var airframe_timer_active := _airframe_fail_timer != null \
			and is_instance_valid(_airframe_fail_timer) and not _airframe_fail_timer.is_stopped()
	if (_pending_airframe_fail or airframe_timer_active) \
			and not _mission_finished and not _victory_scheduled:
		if airframe_timer_active:
			_airframe_fail_timer.stop()
		_pending_airframe_fail = false
		_pending_kamikaze_respawn = false
		_pending_post_drop_rearm = false
		_resolve_airframe_exhausted()
		return
	var kam_timer_active := _kamikaze_respawn_timer != null \
			and is_instance_valid(_kamikaze_respawn_timer) and not _kamikaze_respawn_timer.is_stopped()
	if (_pending_kamikaze_respawn or kam_timer_active) \
			and not _mission_finished and not _victory_scheduled:
		if kam_timer_active:
			_kamikaze_respawn_timer.stop()
		_pending_kamikaze_respawn = false
		_pending_post_drop_rearm = false
		call_deferred("_execute_kamikaze_respawn")
		return
	if _pending_post_drop_rearm and not _mission_finished and not _victory_scheduled:
		_pending_post_drop_rearm = false
		call_deferred("_execute_drop_rearm")
		return
	_pending_kamikaze_respawn = false
	_pending_post_drop_rearm = false
	if had_paused_drone and not _mission_finished and not _victory_scheduled:
		var drone := get_node_or_null("Drone") as Drone
		if drone != null and is_instance_valid(drone) and drone.visible:
			drone.linear_velocity = Vector3.ZERO
			drone.angular_velocity = Vector3.ZERO
			if drone.has_method("reset_motion_history"):
				drone.reset_motion_history()
			drone.freeze = false


func _register_objective(unit: Node, primary: bool, reserved: bool = false) -> void:
	# Entities leave their physics groups before emitting destroyed.
	unit.set_meta("is_primary_target", primary)
	unit.add_to_group("primary_combat_target" if primary else "bonus_combat_target")
	if primary and not reserved:
		_mission_targets_total += 1


func _credit_destruction(unit: Node) -> bool:
	if _mission_finished or not is_instance_valid(unit) or unit.has_meta("kill_credited"):
		return false
	if unit.get("is_destroyed") != true or unit.get("health") != 0.0:
		return false
	unit.set_meta("kill_credited", true)
	if unit.get_meta("is_primary_target", false):
		_mission_targets_destroyed += 1
	return true


func _on_vehicle_destroyed(points: int, kind: int, vehicle: Vehicle = null) -> void:
	if not _credit_destruction(vehicle):
		return
	_kills[kind] = int(_kills.get(kind, 0)) + 1
	_score += points
	var is_primary_target := bool(vehicle.get_meta("is_primary_target", false))
	# The interception missiles reuse the SHAHED vehicle kind, but the kill feed
	# must name them correctly.
	var target_label := _kind_name(kind)
	if vehicle != null and is_instance_valid(vehicle) \
			and String(vehicle.get("variant")) == "cruise_missile":
		target_label = _txt("КРИЛАТА РАКЕТА", "CRUISE MISSILE")
	elif vehicle != null and is_instance_valid(vehicle):
		match String(vehicle.get("variant")):
			"mlrs": target_label = _txt("РСЗВ", "MLRS")
			"spaag": target_label = _txt("ЗЕНІТНА ППО", "MOBILE AA")
			"recon_uav": target_label = _txt("БПЛА-РОЗВІДНИК", "RECON UAV")
			"ew_truck":
				target_label = _txt("МОБІЛЬНА СТАНЦІЯ РЕБ", "MOBILE EW TRUCK")
				CareerProgressionScript.increment_stat("mobile_ew_kills", 1, true)
				ContractManagerScript.report_event("mobile_ew_kill", 1)
	if _vision_mode == VisionMode.FLIR_WHITE_HOT or _vision_mode == VisionMode.FLIR_BLACK_HOT:
		CareerProgressionScript.increment_stat("flir_kills", 1, true)
		ContractManagerScript.report_event("flir_kill", 1)
		if _battlefield_director != null and _battlefield_director.active_smoke_count() > 0:
			CareerProgressionScript.increment_stat("smoke_flir_kills", 1, true)
	if _mp_bridge != null and is_instance_valid(_mp_bridge) and _mp_bridge.has_method("report_coop_kill"):
		_mp_bridge.call("report_coop_kill", target_label, points)
	if Global.play_mode == Global.PlayMode.COMBAT:
		var combat := get_node_or_null("CombatSystem")
		if combat != null and combat.has_method("add_bonus_score"):
			if is_primary_target:
				combat.call("add_bonus_score", points, "%s (%s %d/%d)" % [
					target_label, _txt("ОСН.", "MAIN"),
					_mission_targets_destroyed, _mission_targets_total
				])
			else:
				combat.call("add_bonus_score", points, "%s +%d (%s %d/%d)" % [
					target_label, points, _txt("ОСН.", "MAIN"),
					_mission_targets_destroyed, _mission_targets_total
				])
		if is_primary_target:
			_set_flash("%s (%s %d/%d)" % [
				target_label, _txt("ОСН.", "MAIN"),
				_mission_targets_destroyed, _mission_targets_total
			])
		else:
			_set_flash("%s +%d (%s %d/%d)" % [
				target_label, points, _txt("ОСН.", "MAIN"),
				_mission_targets_destroyed, _mission_targets_total
			])
		var drone := get_node_or_null("Drone") as Node3D
		var impact_pos := vehicle.global_position if (vehicle != null and is_instance_valid(vehicle)) \
				else (drone.global_position if drone != null else Vector3.ZERO)
		_last_strike_pos = impact_pos
		var last_ordnance_spent := _ammo_count() <= 0 and _active_dropped_payloads <= 0
		var is_key: bool = is_primary_target \
				or kind in [Vehicle.Kind.TANK, Vehicle.Kind.BMP, Vehicle.Kind.APC, Vehicle.Kind.HELI, Vehicle.Kind.SHAHED, Vehicle.Kind.SAM] \
				or last_ordnance_spent
		var will_kc := is_key and (not _has_mounted_weapon() or _mission_targets_destroyed >= _mission_targets_total) and _can_trigger_kill_cam()
		if is_key and (not _has_mounted_weapon() or _mission_targets_destroyed >= _mission_targets_total):
			call_deferred("_maybe_trigger_kill_cam", impact_pos, true)
		var kc_active := will_kc or (_kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active())
		if is_primary_target and not _radio_beat_03_sent:
			_radio_beat_03_sent = true
			_play_radio_callout(
				_txt("Штаб! Пряме влучання в моторний відсік! Спостерігаю вторинну детонацію боєкомплекту!",
					"HQ! Direct hit on the engine deck! Secondary ammo cook-off confirmed!"),
				true, "03")
		elif is_primary_target:
			var is_crit := bool(vehicle.get_meta("critical_weak_spot_kill", false)) if vehicle != null else false
			if is_crit:
				_set_flash(_txt("★ ДЕТОНАЦІЯ БК! УРАЗЛИВА ЗОНА +200 ОЧОК", "★ AMMO COOK-OFF! WEAK SPOT +200 PTS"))
			_play_radio_callout("%s — %s" % [_txt("ЦІЛЬ ЗНИЩЕНО", "TARGET DESTROYED"), _kind_name(kind)])
		CombatSfxScript.play_hitmarker(self, true)
		_advance_phase_after_kill(is_primary_target, kc_active and _mission_targets_destroyed >= _mission_targets_total)
	else:
		CombatSfxScript.play_hitmarker(self, true)
		_set_flash("%s +%d" % [_kind_name(kind), points])
	_try_auto_refill_ammo()
	_register_kill_streak()


func _open_infantry_position(hint: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	for i in range(161):
		var angle := float(i) * 2.399963
		var radius := 0.0 if i == 0 else 2.0 + i * 0.65
		var point := hint + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if absf(point.x) > MAP_GROUND_SAFE or absf(point.z) > MAP_GROUND_SAFE:
			continue
		var occupied := false
		for unit in _infantry_units:
			if is_instance_valid(unit) and Vector2(unit.global_position.x - point.x, unit.global_position.z - point.z).length_squared() < 9.0:
				occupied = true
				break
		if not occupied:
			for veh in _vehicles:
				if is_instance_valid(veh) and int(veh.kind) != Vehicle.Kind.HELI and int(veh.kind) != Vehicle.Kind.SHAHED:
					if Vector2(veh.global_position.x - point.x, veh.global_position.z - point.z).length_squared() < 144.0:
						occupied = true
						break
		if occupied:
			continue
		var pos := EnemyRiflemanScript.open_spawn(self, space, point)
		if pos.is_finite():
			return pos
	return Vector3.INF


func _add_mission_infantry(pos: Vector3, patrol_axis: Vector3, patrol_dist: float,
		patrol_spd: float, count_as_primary: bool = true,
		variant: String = "") -> Node3D:
	if not count_as_primary \
			and QualityManager.get_active_level() == QualityManager.Level.LOW:
		# LOW caps decorative patrols rather than removing all guards and
		# reinforcement waves so objectives still push back dynamically.
		if _low_bonus_infantry_count >= 8:
			return null
		_low_bonus_infantry_count += 1
	if _offset_targets:
		pos += _mission_offset
	# Spread coincident spawns into parallel lanes perpendicular to the
	# patrol axis so a 15-20 strong squad does not stack into one clump.
	var lane_idx := _infantry_units.size() % 5 - 2
	if lane_idx != 0 and patrol_axis.length_squared() > 0.001:
		var pat_flat := Vector3(patrol_axis.x, 0.0, patrol_axis.z).normalized()
		var lane_perp := Vector3(-pat_flat.z, 0.0, pat_flat.x)
		pos += lane_perp * float(lane_idx) * 7.5
	pos = _clamp_ground_vec3(pos)
	if not frontline_map.is_empty():
		if not _is_ground_spot_clear(pos.x, pos.z):
			var dry := _find_dry_spot(pos.x, pos.z)
			pos.x = dry.x
			pos.z = dry.y
	var safe_inf := _ensure_enemy_xz_clearance(
			Vector2(pos.x, pos.z), 105.0, MAP_GROUND_SAFE, false)
	var spread_inf := _spread_away_from_existing(
			safe_inf, 16.0, 18.0, 14.0, MAP_GROUND_SAFE - 10.0)
	pos.x = spread_inf.x
	pos.z = spread_inf.y
	var ground_pos := _open_infantry_position(pos)
	if not ground_pos.is_finite():
		push_warning("No open infantry spawn near %s" % pos)
		return null
	var unit := EnemyRiflemanScript.new()
	unit.name = "MissionInfantry_%d" % _infantry_units.size()
	unit.variant = variant
	if variant == "spetsnaz":
		unit.max_health = 75.0
		unit.points = 220
	add_child(unit)
	unit.global_position = ground_pos
	var dir := patrol_axis.normalized() if patrol_axis.length_squared() > 0.001 else Vector3.FORWARD
	unit.rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
	unit.set_patrol(ground_pos, dir, patrol_dist, patrol_spd)
	if not bool(unit.call("_can_step", dir, 0.85)) and not bool(unit.call("_can_step", -dir, 0.85)):
		unit.call("_reanchor_open_patrol")
		var open_ax: Vector3 = unit.get("_patrol_axis")
		if open_ax.length_squared() > 0.001:
			unit.rotation = Vector3(0.0, atan2(-open_ax.x, -open_ax.z), 0.0)
	_register_objective(unit, count_as_primary)
	_infantry_units.append(unit)
	unit.destroyed.connect(_on_infantry_unit_destroyed.bind(count_as_primary, unit))
	return unit


func _on_infantry_unit_destroyed(points: int, is_primary: bool, unit: Node3D = null) -> void:
	if not _credit_destruction(unit):
		return
	_kills["INF"] = int(_kills.get("INF", 0)) + 1
	_score += points
	if unit != null and is_instance_valid(unit):
		var ivar := str(unit.get("variant"))
		if ivar == "shotgun" or ivar == "ew_rifle":
			CareerProgressionScript.increment_stat("cuas_kills", 1, true)
			ContractManagerScript.report_event("cuas_kill", 1)
	if _vision_mode == VisionMode.FLIR_WHITE_HOT or _vision_mode == VisionMode.FLIR_BLACK_HOT:
		CareerProgressionScript.increment_stat("flir_kills", 1, true)
		ContractManagerScript.report_event("flir_kill", 1)
	var flash_msg := ""
	if is_primary:
		flash_msg = "%s %d/%d)" % [
			_txt("ПІХОТИНЕЦЬ (ОСН.", "INFANTRY (MAIN"),
			_mission_targets_destroyed, _mission_targets_total
		]
	else:
		flash_msg = "%s +%d (%s %d/%d)" % [
			_txt("ПІДКРІПЛЕННЯ", "REINFORCEMENT"),
			points,
			_txt("ОСН.", "MAIN"),
			_mission_targets_destroyed, _mission_targets_total
		]
	var combat := get_node_or_null("CombatSystem")
	if combat != null and combat.has_method("add_bonus_score"):
		combat.call("add_bonus_score", points, flash_msg)
	_set_flash(flash_msg)
	var trigger_inf_kc := is_primary or (Global.play_mode == Global.PlayMode.COMBAT \
			and _ammo_count() <= 0 and _active_dropped_payloads <= 0)
	if _has_mounted_weapon() and _mission_targets_destroyed < _mission_targets_total:
		trigger_inf_kc = false
	var will_kc := trigger_inf_kc and _can_trigger_kill_cam()
	if trigger_inf_kc:
		var drone := get_node_or_null("Drone") as Node3D
		var impact_pos := unit.global_position if (unit != null and is_instance_valid(unit)) \
				else (drone.global_position if drone != null else Vector3.ZERO)
		call_deferred("_maybe_trigger_kill_cam", impact_pos, true)
	var kc_active := will_kc or (_kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active())
	if is_primary:
		if not _radio_beat_03_sent and _mission_targets_destroyed >= _mission_targets_total:
			_radio_beat_03_sent = true
			_play_radio_callout(
				_txt("Штаб! Пряме влучання в сектор! Ціль ліквідовано!",
					"HQ! Direct hit on target sector! Enemy neutralized!"),
				true, "03")
		else:
			_play_radio_callout(_txt("ЦІЛЬ ЗНИЩЕНО — ПІХОТА", "TARGET DESTROYED — INFANTRY"))
	CombatSfxScript.play_hitmarker(self, true)
	_advance_phase_after_kill(is_primary, kc_active and _mission_targets_destroyed >= _mission_targets_total)
	_try_auto_refill_ammo()
	_register_kill_streak()


func _advance_phase_after_kill(is_primary: bool, defer_for_kill_cam: bool) -> void:
	if is_primary and _mission_phase_active and _mission_phase == 0 \
			and not _mission_finished and _mission_targets_destroyed < _mission_targets_total:
		_enter_strike_phase()
	if defer_for_kill_cam:
		_pending_combat_complete = true
	else:
		_check_combat_mission_complete()


func _strike_objectives_done() -> bool:
	if _mission_targets_total <= 0 or Global.special_mission in [1, 2, 3, 4, 11, 13]:
		return false
	# A breach resolves a wave slot but never credits a kill.
	var leaks := _intercept_leaks if Global.special_mission == 10 else 0
	return leaks < MISSILE_MAX_LEAKS and _mission_targets_destroyed + leaks >= _mission_targets_total


func _check_combat_mission_complete() -> void:
	if _mission_finished or _victory_scheduled or not _strike_objectives_done():
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_pending_combat_complete = true
		return
	# Wait for the whole blast, including secondary targets and the accuracy
	# event. The countdown must not override an already earned victory.
	_mission_phase_active = false
	_special_extract_active = false
	_victory_scheduled = true
	_pending_airframe_fail = false
	_pending_kamikaze_respawn = false
	if _victory_timer == null or not is_instance_valid(_victory_timer):
		_victory_timer = Timer.new()
		_victory_timer.name = "VictoryDeferTimer"
		_victory_timer.one_shot = true
		_victory_timer.timeout.connect(_on_victory_timer_timeout)
		add_child(_victory_timer)
	_victory_timer.start(0.8)


func _on_victory_timer_timeout() -> void:
	if not is_instance_valid(self) or _mission_finished:
		return
	if Global.special_mission > 0:
		_finish_special_success()
	else:
		_finish_mission(_txt("МІСІЮ %d/20 ВИКОНАНО!", "MISSION %d/20 COMPLETE!") % Global.combat_mission)


static var _weather_dust_tex_cache: GradientTexture2D = null
static var _weather_rain_tex_cache: GradientTexture2D = null
static var _weather_dust_quad_cache: QuadMesh = null
static var _weather_rain_quad_cache: QuadMesh = null


static func _get_weather_particle_tex(is_rain: bool) -> GradientTexture2D:
	if is_rain:
		if _weather_rain_tex_cache == null:
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.35, 0.85, 1.0])
			g.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 0.85),
				Color(1.0, 1.0, 1.0, 0.45),
				Color(1.0, 1.0, 1.0, 0.0),
				Color(1.0, 1.0, 1.0, 0.0),
			])
			var t := GradientTexture2D.new()
			t.width = 16
			t.height = 32
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(0.95, 0.5)
			t.gradient = g
			_weather_rain_tex_cache = t
		return _weather_rain_tex_cache
	if _weather_dust_tex_cache == null:
		var g2 := Gradient.new()
		g2.offsets = PackedFloat32Array([0.0, 0.32, 0.68, 0.92, 1.0])
		g2.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.85),
			Color(1.0, 1.0, 1.0, 0.48),
			Color(1.0, 1.0, 1.0, 0.14),
			Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		var t2 := GradientTexture2D.new()
		t2.width = 64
		t2.height = 64
		t2.fill = GradientTexture2D.FILL_RADIAL
		t2.fill_from = Vector2(0.5, 0.5)
		t2.fill_to = Vector2(0.95, 0.5)
		t2.gradient = g2
		_weather_dust_tex_cache = t2
	return _weather_dust_tex_cache


func _make_weather_particles(color: Color, direction: Vector3, speed: float,
		size: float, extents: Vector3, amount: int, is_rain: bool = false) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 0.85 if is_rain else 3.2
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-400.0, -400.0, -400.0), Vector3(800.0, 800.0, 800.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = direction
	process.spread = 4.0 if is_rain else 18.0
	process.initial_velocity_min = speed * 0.85
	process.initial_velocity_max = speed * 1.15
	process.gravity = Vector3(0.0, -9.8, 0.0) if is_rain else Vector3.ZERO
	process.scale_min = size * 0.85 if is_rain else 0.75
	process.scale_max = size * 1.25 if is_rain else 1.75
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.75, 1.0])
	ramp.colors = PackedColorArray([
		Color(color.r, color.g, color.b, 0.0),
		Color(color.r, color.g, color.b, color.a if is_rain else minf(color.a, 0.22)),
		Color(color.r, color.g, color.b, (color.a * 0.8) if is_rain else minf(color.a * 0.65, 0.16)),
		Color(color.r, color.g, color.b, 0.0),
	])
	var rtex := GradientTexture1D.new()
	rtex.gradient = ramp
	process.color_ramp = rtex
	particles.process_material = process
	var mesh: QuadMesh = _weather_rain_quad_cache if is_rain else _weather_dust_quad_cache
	if mesh == null:
		mesh = QuadMesh.new()
		mesh.size = Vector2(0.025, 0.72) if is_rain else Vector2(1.05, 1.05)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = _get_weather_particle_tex(is_rain)
		material.albedo_color = Color.WHITE
		material.vertex_color_use_as_albedo = true
		material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if is_rain else BaseMaterial3D.BILLBOARD_PARTICLES
		material.billboard_keep_scale = true
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.disable_receive_shadows = true
		mesh.material = material
		if is_rain:
			_weather_rain_quad_cache = mesh
		else:
			_weather_dust_quad_cache = mesh
	particles.draw_pass_1 = mesh
	return particles


func _init_level_rain_lens() -> void:
	# BigLevel manages RainLensOverlay via _setup_weather() so it never duplicates Level's layer.
	pass


func _setup_weather() -> void:
	_weather = clampi(int(GameSettings.hud_config.get("weather", 0)), 0, 4)
	# Layer 11 renders lens water droplets crisply above FPVOverlay (10) and under HUD (12).
	if _rain_lens_overlay == null or not is_instance_valid(_rain_lens_overlay):
		var existing_rl := get_node_or_null("RainLensOverlay") as CanvasLayer
		if existing_rl != null and is_instance_valid(existing_rl):
			_rain_lens_overlay = existing_rl
		else:
			_rain_lens_overlay = RainLensOverlayScript.new()
			_rain_lens_overlay.name = "RainLensOverlay"
			add_child(_rain_lens_overlay)
	if _rain_lens_overlay.has_method("setup"):
		_rain_lens_overlay.setup(get_node_or_null("Drone") as Node3D)
	if not GameSettings.hud_config_updated.is_connected(_on_weather_hud_config_updated):
		GameSettings.hud_config_updated.connect(_on_weather_hud_config_updated)
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	var q := QualityManagerScript.get_active_level()
	var rain_amt := 480 if q == QualityManagerScript.Level.LOW else (780 if q == QualityManagerScript.Level.MEDIUM else 1100)
	var dust_amt := 120 if q == QualityManagerScript.Level.LOW else (220 if q == QualityManagerScript.Level.MEDIUM else 350)
	_rain = _make_weather_particles(Color(0.80, 0.88, 0.98, 0.42),
			Vector3(0.08, -1.0, 0.03), 24.0, 1.0, Vector3(13.0, 7.0, 13.0), rain_amt, true)
	_dust = _make_weather_particles(Color(0.72, 0.60, 0.40, 0.35),
			Vector3(1.0, 0.06, 0.2), 5.0, 3.0, Vector3(24.0, 10.0, 24.0), dust_amt, false)
	add_child(_rain)
	add_child(_dust)
	if cam == null:
		_sync_rain_lens_overlay()
		return
	_lightning_light = get_node_or_null("Sun") as DirectionalLight3D
	if _lightning_light == null:
		_lightning_light = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if _lightning_light == null:
		for ch in get_children():
			if ch is DirectionalLight3D:
				_lightning_light = ch
				break
	if _lightning_light != null:
		_sun_light_energy_default = _lightning_light.light_energy
		_sun_light_color_default = _lightning_light.light_color
		_weather_defaults_cached = true

	var weather_env := OS.get_environment("DRONE_WEATHER").to_lower()
	if weather_env == "rain":
		_weather = 1
	elif weather_env == "storm" or weather_env == "thunder":
		_weather = 2
	elif weather_env == "night":
		_weather = 3
	elif weather_env == "dust":
		_weather = 4

	var vision_env := OS.get_environment("DRONE_VISION").to_lower()
	if vision_env == "nvg":
		_vision_mode = VisionMode.NVG
	elif vision_env == "flir" or vision_env == "white_hot":
		_vision_mode = VisionMode.FLIR_WHITE_HOT
	elif vision_env == "black_hot":
		_vision_mode = VisionMode.FLIR_BLACK_HOT
	if weather_env.is_empty() and Global.play_mode == Global.PlayMode.COMBAT:
		var diff_weather := Global.get_difficulty_default_weather(
				Global.combat_mission, Global.special_mission, frontline_map)
		if diff_weather > 0:
			_weather = diff_weather
	if Global.special_mission == 5 or Global.special_mission == 12:
		# Night strike / Hold until dawn: force the night palette at start.
		_weather = 3
	_apply_weather()
	_sync_rain_lens_overlay()


func _apply_weather() -> void:
	# Rain/Storm only; reads the persisted FX toggle through the sync helper.
	_sync_rain_lens_overlay()
	if _rain != null:
		_rain.emitting = (_weather == 1 or _weather == 2)
		_rain.visible = _rain.emitting
	if _dust != null:
		_dust.emitting = (_weather == 4)
		_dust.visible = _dust.emitting
	if not frontline_map.is_empty():
		_tune_map_environment()
	else:
		_sync_terrain_and_water_shaders()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var fill := get_node_or_null("FillLight") as DirectionalLight3D
	if _lightning_light != null:
		if not _weather_defaults_cached and _weather == 0:
			_sun_light_energy_default = _lightning_light.light_energy
			_sun_light_color_default = _lightning_light.light_color
			_weather_defaults_cached = true
		match _weather:
			1: # Rain: overcast cool skylight
				_lightning_light.light_energy = _sun_light_energy_default * 0.56
				_lightning_light.light_color = Color(0.76, 0.83, 0.93)
			2: # Storm: dramatic dark overcast + thunder
				_lightning_light.light_energy = _sun_light_energy_default * 0.34
				_lightning_light.light_color = Color(0.62, 0.70, 0.86)
				_thunder_timer = randf_range(12.0, 22.0)
			3: # Night: crisp readable moonlit silver-blue lighting
				_lightning_light.light_energy = 0.28
				_lightning_light.light_color = Color(0.62, 0.78, 1.0)
			4: # Dust: warm sunlit dust storm
				_lightning_light.light_energy = _sun_light_energy_default * 0.74
				_lightning_light.light_color = Color(1.0, 0.85, 0.62)
			_: # Clear day
				_lightning_light.light_energy = _sun_light_energy_default
				_lightning_light.light_color = _sun_light_color_default
	var night_dim_val := 1.0
	var haze_col := _horizon_haze_default
	var night_gain_val := 1.0
	if we != null and we.environment != null:
		match _weather:
			1:
				we.environment.tonemap_exposure = 1.02
				we.environment.adjustment_brightness = 0.98
				we.environment.adjustment_saturation = 0.86
				we.environment.ambient_light_color = Color(0.48, 0.56, 0.68)
				we.environment.ambient_light_energy = 0.64
				we.environment.background_energy_multiplier = 0.58
				we.environment.fog_density = 0.0017
				we.environment.fog_light_color = Color(0.52, 0.59, 0.68)
				we.environment.fog_sky_affect = 0.48
				night_dim_val = 0.74
				haze_col = Color(0.50, 0.56, 0.64, 1.0)
				night_gain_val = 1.35
			2:
				we.environment.tonemap_exposure = 0.98
				we.environment.adjustment_brightness = 0.96
				we.environment.adjustment_saturation = 0.76
				we.environment.ambient_light_color = Color(0.32, 0.40, 0.55)
				we.environment.ambient_light_energy = 0.48
				we.environment.background_energy_multiplier = 0.36
				we.environment.fog_density = 0.0025
				we.environment.fog_light_color = Color(0.32, 0.38, 0.48)
				we.environment.fog_sky_affect = 0.64
				night_dim_val = 0.50
				haze_col = Color(0.32, 0.38, 0.46, 1.0)
				night_gain_val = 1.65
			3:
				we.environment.tonemap_exposure = 1.24
				we.environment.adjustment_brightness = 1.08
				we.environment.adjustment_saturation = 0.80
				we.environment.ambient_light_color = Color(0.32, 0.48, 0.76)
				we.environment.ambient_light_energy = 0.68
				we.environment.ambient_light_sky_contribution = 0.35
				we.environment.background_energy_multiplier = 0.28
				we.environment.fog_density = 0.0012
				we.environment.fog_light_color = Color(0.09, 0.16, 0.27)
				we.environment.fog_sky_affect = 0.42
				if fill != null:
					fill.light_energy = 0.36
				night_dim_val = 0.34
				haze_col = Color(0.09, 0.15, 0.25, 1.0)
				night_gain_val = 4.6
			4:
				we.environment.tonemap_exposure = 1.04
				we.environment.adjustment_brightness = 1.00
				we.environment.adjustment_saturation = 0.90
				we.environment.ambient_light_color = Color(0.76, 0.64, 0.46)
				we.environment.ambient_light_energy = 0.68
				we.environment.background_energy_multiplier = 0.74
				we.environment.fog_density = 0.0024
				we.environment.fog_light_color = Color(0.76, 0.65, 0.48)
				we.environment.fog_sky_affect = 0.56
				night_dim_val = 0.78
				haze_col = Color(0.72, 0.62, 0.46, 1.0)
				night_gain_val = 1.35
			_:
				if frontline_map != "promzona_plavni":
					we.environment.tonemap_exposure = 1.05
					we.environment.adjustment_brightness = 1.00
					we.environment.adjustment_saturation = 1.06
				we.environment.fog_sky_affect = 0.18
				if frontline_map.is_empty():
					we.environment.ambient_light_color = Color(0.62, 0.68, 0.76)
					we.environment.ambient_light_energy = 0.75
					we.environment.background_energy_multiplier = 1.0
					we.environment.fog_density = 0.00045
					we.environment.fog_light_color = Color(0.68, 0.74, 0.80)
					if fill != null:
						fill.light_energy = maxf(fill.light_energy, 0.38)
				night_dim_val = 1.0
				haze_col = _horizon_haze_default
				night_gain_val = 1.0
	var mtn := get_node_or_null("FrontlineTerrain/MountainBackdrop") as MeshInstance3D
	if mtn != null and mtn.material_override is ShaderMaterial:
		(mtn.material_override as ShaderMaterial).set_shader_parameter("night_dim", night_dim_val)
	var horizon := get_node_or_null("FrontlineTerrain/HorizonRing") as MeshInstance3D
	if horizon != null and horizon.material_override is ShaderMaterial:
		(horizon.material_override as ShaderMaterial).set_shader_parameter("haze_color", haze_col)
	if _vision_material != null:
		_vision_material.set_shader_parameter("night_gain", night_gain_val)
	var fpv_ov := get_node_or_null("FPVOverlay")
	if fpv_ov != null and fpv_ov.get("_material") is ShaderMaterial:
		(fpv_ov.get("_material") as ShaderMaterial).set_shader_parameter("night_gain", night_gain_val)
	match _weather:
		1:
			_set_flash(LocScript.t("WEATHER_RAIN"))
		2:
			_set_flash(LocScript.t("WEATHER_STORM"))
		3:
			_set_flash(LocScript.t("WEATHER_NIGHT"))
		4:
			_set_flash(LocScript.t("WEATHER_DUST"))
		_:
			_set_flash(LocScript.t("WEATHER_CLEAR"))


func _sync_rain_lens_overlay() -> void:
	if _rain_lens_overlay == null or not is_instance_valid(_rain_lens_overlay):
		return
	var fx_enabled := bool(GameSettings.hud_config.get("rain_lens_fx", true))
	_rain_lens_overlay.set_weather_state(_weather, fx_enabled)


## Weather/FX can change mid-flight from the phone settings or the quick drawer.
## Re-apply the whole weather when the preset changed, otherwise only sync the
## lens layer (zero work in Clear/Night/Dust).
func _on_weather_hud_config_updated() -> void:
	var cfg_weather := clampi(int(GameSettings.hud_config.get("weather", 0)), 0, 4)
	if cfg_weather != _weather:
		_weather = cfg_weather
		_apply_weather()
	else:
		_sync_rain_lens_overlay()


func trigger_lightning() -> void:
	_lightning_flash_timer = 0.40
	if _lightning_light != null:
		_lightning_light.light_energy = _sun_light_energy_default * 3.5
	var d_node := get_node_or_null("Drone") as Node3D
	var thunder_pos := d_node.global_position if d_node != null else Vector3.ZERO
	CombatSfxScript.play_thunder(self, thunder_pos, 4.0)
	_route_last_sfx_bus(&"Combat")

func _setup_vision_overlay() -> void:
	if _vision_overlay == null:
		var canvas := CanvasLayer.new()
		canvas.layer = 10
		add_child(canvas)
		var bbc := BackBufferCopy.new()
		bbc.name = "VisionBBC"
		bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		canvas.add_child(bbc)
		_vision_overlay = ColorRect.new()
		_vision_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vision_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shader := load("res://shaders/tactical_vision.gdshader") as Shader
		if shader != null:
			_vision_material = ShaderMaterial.new()
			_vision_material.shader = shader
			_vision_overlay.material = _vision_material
		canvas.add_child(_vision_overlay)
	_apply_vision_mode()


func _apply_vision_mode() -> void:
	var is_flir := (_vision_mode == VisionMode.FLIR_WHITE_HOT or _vision_mode == VisionMode.FLIR_BLACK_HOT)
	if _thermal_vision != null and is_instance_valid(_thermal_vision):
		_thermal_vision.set_vision_mode(int(_vision_mode))
	if _vision_material != null:
		_vision_material.set_shader_parameter("vision_mode", int(_vision_mode))
		var gain := 4.6 if _weather == 3 else (1.65 if _weather == 2 else (1.35 if (_weather == 1 or _weather == 4) else 1.0))
		if _day_night_cycle != null and is_instance_valid(_day_night_cycle):
			gain = maxf(gain, _day_night_cycle.computed_night_gain)
		_vision_material.set_shader_parameter("night_gain", gain)
		_vision_material.set_shader_parameter("flir_physical_pass", 1.0 if is_flir else 0.0)
	if _vision_overlay != null:
		_vision_overlay.visible = (_vision_mode != VisionMode.NORMAL)
	var fpv_ov := get_node_or_null("FPVOverlay") as CanvasLayer
	if fpv_ov != null and fpv_ov.has_method("_update_auto_visibility"):
		if _vision_mode != VisionMode.NORMAL:
			fpv_ov.visible = false
		else:
			fpv_ov.call("_update_auto_visibility")
	match _vision_mode:
		VisionMode.NVG:
			_set_flash(LocScript.t("VISION_NVG"))
		VisionMode.FLIR_WHITE_HOT:
			_set_flash(LocScript.t("VISION_WHITE_HOT"))
		VisionMode.FLIR_BLACK_HOT:
			_set_flash(LocScript.t("VISION_BLACK_HOT"))
		_:
			_set_flash(LocScript.t("VISION_NORMAL"))


func cycle_vision_mode() -> void:
	_vision_mode = int((int(_vision_mode) + 1) % 4) as VisionMode
	_apply_vision_mode()


func _apply_osd_colors() -> void:
	var cols: Dictionary = LocScript.get_palette_colors()
	var txt_col: Color = cols.get("text", Color.WHITE)
	var prim_col: Color = cols.get("primary", Color.WHITE)
	var acc_col: Color = cols.get("accent", Color.GREEN)

	if _hud_label != null:
		_hud_label.add_theme_color_override("font_color", txt_col)
	if _telem_left != null:
		_telem_left.add_theme_color_override("font_color", txt_col)
	if _telem_right != null:
		_telem_right.add_theme_color_override("font_color", txt_col)
	if _nav_marker != null:
		_nav_marker.add_theme_color_override("font_color", prim_col)
	if _stick_overlay != null and _stick_overlay.has_method("set_accent_color"):
		_stick_overlay.call("set_accent_color", acc_col)


func _setup_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Audio.reset_mission_buses()
	_wind_player = AudioStreamPlayer.new()
	_wind_player.stream = CombatSfxScript.wind_stream()
	_wind_player.volume_db = -46.0
	_wind_player.bus = "Wind"
	add_child(_wind_player)
	_wind_player.play()
	_ambient_env_player = AudioStreamPlayer.new()
	_ambient_env_player.stream = CombatSfxScript.ambient_outdoor_stream()
	_ambient_env_player.volume_db = -28.0
	_ambient_env_player.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Wind"
	add_child(_ambient_env_player)
	_ambient_env_player.play()
	_beeper_player = AudioStreamPlayer.new()
	_beeper_player.stream = CombatSfxScript.beeper_stream()
	_beeper_player.volume_db = -14.0
	_beeper_player.bus = "Warning"
	add_child(_beeper_player)
	_alert_player = AudioStreamPlayer.new()
	_alert_player.volume_db = -9.0
	_alert_player.bus = "Warning"
	add_child(_alert_player)
	_ew_crackle_player = AudioStreamPlayer.new()
	_ew_crackle_player.stream = CombatSfxScript.ew_crackle_stream()
	_ew_crackle_player.volume_db = -80.0
	_ew_crackle_player.bus = "Warning"
	add_child(_ew_crackle_player)
	_rain_ambient_player = AudioStreamPlayer.new()
	_rain_ambient_player.stream = CombatSfxScript.rain_ambient_stream()
	_rain_ambient_player.volume_db = -80.0
	_rain_ambient_player.bus = "Wind"
	add_child(_rain_ambient_player)
	var bg_track: AudioStream = Audio.get_gameplay_soundtrack_stream() if Audio != null and Audio.has_method("get_gameplay_soundtrack_stream") else null
	if bg_track == null and Global.play_mode == Global.PlayMode.COMBAT:
		bg_track = CombatSfxScript.combat_music_stream()
	if bg_track != null:
		_combat_music = AudioStreamPlayer.new()
		_combat_music.stream = bg_track
		_combat_music.volume_db = -11.0
		_combat_music.bus = "Music"
		add_child(_combat_music)
		_combat_music.play()


## Dynamic combat mix: calm recon bed, a tighter strike layer when the drone is
## in the target area, and a quieter extract bed.  The music stays on one
## procedural stream, but its level follows the mission phase and the nearest
## threat, so contact feels different from a quiet transit.
func _update_audio_mix(delta: float) -> void:
	_audio_mix_tick -= delta
	if _audio_mix_tick <= 0.0:
		_audio_mix_tick = 0.45
		if _combat_music != null:
			var target_db := -10.5
			if Global.play_mode == Global.PlayMode.COMBAT:
				match _mission_phase:
					0:
						target_db = -11.5
					2:
						target_db = -10.0
					_:
						target_db = -9.0
			var music_drone := _get_perf_drone() as Node3D
			if music_drone != null:
				var nearest_sq := 1e18
				for unit in get_tree().get_nodes_in_group("combat_target"):
					if is_instance_valid(unit) and unit.get("is_destroyed") != true:
						nearest_sq = minf(nearest_sq, music_drone.global_position.distance_squared_to(
								(unit as Node3D).global_position))
				if nearest_sq < 16900.0:
					target_db += 1.0
				if nearest_sq < 4225.0:
					target_db += 0.8
			_combat_music_target_db = clampf(target_db, -13.0, -7.0)
	if _combat_music != null:
		var music_blend := 1.0 - exp(-maxf(delta, 0.001) / 0.12)
		_combat_music.volume_db = lerpf(_combat_music.volume_db,
				_combat_music_target_db, music_blend)

	if _wind_player != null:
		var wind_drone := _get_perf_drone() as Node3D
		if wind_drone != null:
			var drone_velocity := Vector3.ZERO
			if wind_drone is RigidBody3D:
				drone_velocity = (wind_drone as RigidBody3D).linear_velocity
			var airspeed_vec := drone_velocity - _current_wind_vector
			var airspeed := airspeed_vec.length()
			var wind_gust := _current_wind_vector.length()
			var wind_enabled := bool(GameSettings.hud_config.get("wind_sim", false))
			var db_floor := -46.0 if wind_enabled else -50.0
			var target_wind_db := lerpf(db_floor, -6.0,
					clampf((airspeed + wind_gust * 1.6) / 36.0, 0.0, 1.0))
			var target_wind_pitch := clampf(
					0.80 + (airspeed / 55.0) * 0.45 + wind_gust * 0.006, 0.72, 1.60)
			var wind_blend := 1.0 - exp(-maxf(delta, 0.001) / 0.12)
			_wind_player.volume_db = lerpf(_wind_player.volume_db, target_wind_db, wind_blend)
			_wind_player.pitch_scale = lerpf(_wind_player.pitch_scale,
					target_wind_pitch, wind_blend)


func _update_audio_priority(delta: float) -> void:
	_radio_cooldown = maxf(_radio_cooldown - delta, 0.0)
	_audio_duck_timer = maxf(_audio_duck_timer - delta, 0.0)
	if _radio_subtitle_timer > 0.0:
		_radio_subtitle_timer = maxf(_radio_subtitle_timer - delta, 0.0)
		if _radio_subtitle_timer <= 0.0:
			if _radio_subtitle_panel != null:
				_radio_subtitle_panel.visible = false
			elif _radio_subtitle != null:
				_radio_subtitle.visible = false

	var danger := _threat_timer > 0.0
	var link_bad := _reb != null and _reb.limits_enabled \
			and (_reb.link_quality < 0.25 or _reb.in_ew > 0.12)
	var targets := {
		"Engine": -1.5 if danger else 0.0,
		"Wind": -4.0 if danger else 0.0,
		"Ambience": -4.0 if danger else 0.0,
		"Combat": 0.0,
		"Music": -3.0 if danger else 0.0,
	}
	if link_bad:
		targets["Music"] = -4.0
		targets["Wind"] = -4.0
		targets["Ambience"] = -5.0
	var blend := 1.0 - exp(-maxf(delta, 0.001) / 0.12)
	for bus_name in targets.keys():
		var bname := String(bus_name)
		var idx := AudioServer.get_bus_index(bname)
		if idx < 0:
			continue
		var base_lin := 1.0
		if bname == "Music":
			base_lin = float(Audio.audio_settings.get("music_volume", 0.65)) if Audio != null else 0.65
		elif bname == "Ambience":
			var sfx_lin := float(Audio.audio_settings.get("sfx_volume", 0.8)) if Audio != null else 0.8
			var sub_lin := float(Audio.call("get_subbus_volume_linear", bname)) if Audio != null and Audio.has_method("get_subbus_volume_linear") else 1.0
			base_lin = sfx_lin * sub_lin
		elif Audio != null and Audio.has_method("get_subbus_volume_linear"):
			base_lin = float(Audio.call("get_subbus_volume_linear", bname))
		if base_lin <= 0.001:
			AudioServer.set_bus_mute(idx, true)
			continue
		AudioServer.set_bus_mute(idx, false)
		var target_db := linear_to_db(base_lin) + float(targets[bus_name])
		var current := AudioServer.get_bus_volume_db(idx)
		AudioServer.set_bus_volume_db(idx, lerpf(current, target_db, blend))

	if _ew_crackle_player != null:
		var ew := 0.0
		if _reb != null and not _reb.fiber_optic_active:
			ew = clampf(_reb.in_ew, 0.0, 1.0)
		if _reb != null and _reb.limits_enabled and _reb.link_quality < 0.72:
			ew += maxf(0.0, (0.72 - _reb.link_quality) / 0.72) * 0.6
		if _reb != null and _reb.fiber_snapped:
			ew = 1.0
		ew = clampf(ew, 0.0, 1.0)
		var crackle_blend := 1.0 - exp(-maxf(delta, 0.001) / 0.10)
		if ew > 0.05:
			if not _ew_crackle_player.playing:
				_ew_crackle_player.volume_db = -64.0
				_ew_crackle_player.play()
			var duck_offset := 12.0 if _audio_duck_timer > 0.0 else 0.0
			var crackle_target := clampf(-52.0 + ew * 36.0 - duck_offset, -64.0, -14.0)
			_ew_crackle_player.volume_db = lerpf(_ew_crackle_player.volume_db,
					crackle_target, crackle_blend)
		else:
			_ew_crackle_player.volume_db = lerpf(_ew_crackle_player.volume_db,
					-70.0, crackle_blend)
			if _ew_crackle_player.volume_db <= -64.0 and _ew_crackle_player.playing:
				_ew_crackle_player.stop()


func _update_rain_audio(delta: float) -> void:
	if _rain_ambient_player == null:
		return
	var intensity := 0.0
	if _weather == 1:
		intensity = 0.65
	elif _weather == 2:
		intensity = 1.0
	elif _rain != null and _rain.emitting:
		intensity = 0.65
	var loading_muted := Audio.is_loading_muted() if Audio != null and Audio.has_method("is_loading_muted") else false
	var target_db := -70.0
	if intensity > 0.0 and not loading_muted:
		target_db = lerpf(-26.0, -10.0, intensity)
	var rain_blend := 1.0 - exp(-maxf(delta, 0.001) / 0.18)
	if target_db > -69.0:
		if not _rain_ambient_player.playing:
			_rain_ambient_player.play()
	else:
		_rain_ambient_player.volume_db = lerpf(_rain_ambient_player.volume_db,
				target_db, rain_blend)
		if _rain_ambient_player.volume_db <= -69.5:
			_rain_ambient_player.volume_db = -70.0
			if _rain_ambient_player.playing:
				_rain_ambient_player.stop()
		return
	_rain_ambient_player.volume_db = lerpf(_rain_ambient_player.volume_db,
			target_db, rain_blend)


func _on_audio_resumed() -> void:
	_audio_mix_tick = 0.0
	_audio_duck_timer = 0.0
	if _combat_music != null and not _combat_music.playing:
		_combat_music.play()
	var tree := get_tree()
	if tree != null:
		for g in ["vehicle", "air_target"]:
			for node in tree.get_nodes_in_group(g):
				if node != null and is_instance_valid(node) and node.has_method("resume_audio"):
					node.call("resume_audio")
	_update_audio_mix(1.0)
	_update_audio_priority(1.0)


func _kind_name(kind: int) -> String:
	match kind:
		Vehicle.Kind.TANK:
			return _txt("ТАНК", "TANK")
		Vehicle.Kind.APC:
			return _txt("БТР", "APC")
		Vehicle.Kind.TRUCK:
			return _txt("ВАНТАЖІВКА", "TRUCK")
		Vehicle.Kind.BMP:
			return _txt("БМП", "IFV")
		Vehicle.Kind.SAM:
			return _txt("ЗРК", "SAM")
		Vehicle.Kind.HELI:
			return _txt("ГЕЛІКОПТЕР", "HELICOPTER")
		Vehicle.Kind.SHAHED:
			return _txt("УДАРНИЙ БПЛА", "STRIKE UAV")
	return _txt("ЦІЛЬ", "TARGET")


func _loop_waypoints(cx: float, cz: float, radius: float, count: int,
		phase := 0.0) -> Array:
	var points := []
	for i in range(count):
		var t := phase + float(i) / float(count) * TAU
		points.append(Vector3(cx + cos(t) * radius, 0.0, cz + sin(t) * radius))
	return points


func _spawn_vehicles() -> void:
	var lowspec := QualityManager.get_active_level() == QualityManager.Level.LOW
	# civilian traffic circling within the compact arena bounds
	for i in range(2 if lowspec else 6):
		var kind: int = [Vehicle.Kind.TRUCK, Vehicle.Kind.APC, Vehicle.Kind.TANK][i % 3]
		var points := _loop_waypoints(0.0, 0.0, 82.0 + float(i) * 11.0, 5,
				float(i) * 0.9)
		_add_vehicle(kind, points, 8.0 + i, false, false, 0.0, false)
	# a few extras: BMPs and two sightseeing helicopters
	for i in range(1 if lowspec else 2):
		_add_vehicle(Vehicle.Kind.BMP,
				_loop_waypoints(0.0, 0.0, 128.0 + float(i) * 16.0, 6, 0.5 + float(i)),
				7.0, false, false, 0.0, false)
	if not lowspec:
		for i in range(2):
			_add_vehicle(Vehicle.Kind.HELI,
					_loop_waypoints(0.0, 0.0, 130.0 + float(i) * 24.0, 6, float(i) * 1.5),
					11.0, false, false, 55.0 + i * 15.0, false)


## Standalone special-operation spawner.  Campaign missions still go through
## _spawn_combat_mission(); these sorties reuse the same combat sandbox but
## have their own objectives and never write campaign records.
func _spawn_special_or_campaign() -> void:
	if Global.special_mission > 0:
		_spawn_special_mission(Global.special_mission)
	else:
		_spawn_combat_mission(Global.combat_mission)
	_spawn_kamikaze_drones()


## Wave B3: do NOT spawn interceptors at mission start.  The old opener put
## 1-2 hunters in the air before the player had even armed, which turned every
## sortie into a defensive scramble.  This only arms the mid-mission trigger.
func _clear_kamikaze_pool() -> void:
	for n in _kamikaze_pool:
		if n != null and is_instance_valid(n) and (n.get("dormant_pooled") == true):
			(n as Node).queue_free()
	_kamikaze_pool.clear()


func _pop_kamikaze_from_pool() -> Node:
	while not _kamikaze_pool.is_empty():
		var n: Node = _kamikaze_pool.pop_back()
		if n != null and is_instance_valid(n) and n.is_inside_tree() \
				and (n.get("dormant_pooled") == true):
			return n
	return null


func _spawn_kamikaze_drones() -> void:
	_clear_kamikaze_pool()
	_kamikaze_wave_triggered = false
	_kamikaze_wave_count = 0
	if Global.play_mode == Global.PlayMode.COMBAT and is_inside_tree():
		KamikazeDroneScript.prewarm()
		for i in range(2):
			var pooled := KamikazeDroneScript.new()
			pooled.variant = i % 2
			pooled.dormant_pooled = true
			pooled.name = "EnemyKamikazePool_%d" % i
			add_child(pooled)
			_kamikaze_pool.append(pooled)


## Mid-mission trigger: 50% of the objective list down, or 65 s airborne while
## at least 85 m from the launch pad.  Runs once per mission window.
func _maybe_trigger_kamikaze_wave() -> void:
	if not is_inside_tree() or _kamikaze_wave_triggered or _mission_finished or not _mission_started:
		return
	if Global.play_mode != Global.PlayMode.COMBAT:
		return
	# Combat-only check; a freestyle/training sortie can never reach here.
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		return
	var progress_ready := false
	if _mission_targets_total > 0:
		var needed := 1
		if _mission_targets_total > 2:
			needed = int(ceil(float(_mission_targets_total) * 0.50))
		progress_ready = _mission_targets_destroyed >= needed
	var far_ready := false
	if _mission_time >= 65.0:
		var pad := get_node_or_null("Respawn") as Node3D
		var pad_xz := Vector2.ZERO
		if pad != null and is_instance_valid(pad):
			pad_xz = Vector2(pad.global_position.x, pad.global_position.z)
		var player := get_node_or_null("Drone") as Node3D
		if player != null and is_instance_valid(player) and player.is_inside_tree():
			var player_xz := Vector2(player.global_position.x, player.global_position.z)
			far_ready = player_xz.distance_to(pad_xz) >= 85.0
	if progress_ready or far_ready:
		_kamikaze_wave_triggered = true
		call_deferred("_spawn_kamikaze_wave")


## Spawn up to 1-2 interceptors 210-260 m from the player while enforcing the
## live interceptor cap so respawns/waves never swarm the pilot.
func _spawn_kamikaze_wave() -> void:
	if not is_inside_tree() or _mission_finished or not _mission_started:
		return
	var player := get_node_or_null("Drone") as Node3D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree() \
			or not player.global_position.is_finite():
		return
	var tree := get_tree()
	var alive := 0
	if tree != null:
		for node in tree.get_nodes_in_group("enemy_kamikaze"):
			if node == null or not is_instance_valid(node) or node.get("is_destroyed") == true:
				continue
			if (int(node.get("phase")) if node.get("phase") != null else 0) == KamikazeDroneScript.Phase.DEAD:
				continue
			alive += 1
	var max_live := 2 if Global.difficulty == Global.Difficulty.ACE else 1
	var count := maxi(0, max_live - alive)
	if count <= 0:
		return
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	if not fwd.is_finite() or fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var origin := player.global_position
	var bound := MAP_AIR_SAFE - 6.0
	for i in range(count):
		# Pick the ahead/flank heading that keeps the most distance inside the
		# arena.  A fixed 240 m spike would otherwise clamp onto the perimeter
		# whenever the player was near a map edge.
		var best_pos := origin
		var best_dist := -1.0
		for offset in [0.0, 0.55, -0.55, 1.15, -1.15]:
			var dir := fwd.rotated(Vector3.UP, float(offset))
			var dist := randf_range(210.0, 260.0)
			var cand := Vector3(
					clampf(origin.x + dir.x * dist, -bound, bound),
					0.0,
					clampf(origin.z + dir.z * dist, -bound, bound))
			var flat_dist := Vector2(cand.x - origin.x, cand.z - origin.z).length()
			if flat_dist > best_dist:
				best_dist = flat_dist
				best_pos = cand
		var gy := _find_ground_y(best_pos.x, best_pos.z)
		if not is_finite(gy):
			gy = 0.0
		var spawn_pos := Vector3(best_pos.x,
				gy + randf_range(25.0, 45.0), best_pos.z)
		var pooled := _pop_kamikaze_from_pool() as EnemyKamikazeDrone
		var enemy: EnemyKamikazeDrone = pooled
		if enemy != null and is_instance_valid(enemy):
			enemy.name = "EnemyKamikazeWave%d_%d" % [_kamikaze_wave_count, i]
			var cb := _on_kamikaze_destroyed.bind(enemy)
			if not enemy.destroyed.is_connected(cb):
				enemy.destroyed.connect(cb)
			enemy.deploy_from_pool(spawn_pos, false, origin)
		else:
			enemy = KamikazeDroneScript.new()
			enemy.variant = (_kamikaze_wave_count + i) % 2
			enemy.name = "EnemyKamikazeWave%d_%d" % [_kamikaze_wave_count, i]
			enemy.set_primary_target(false)
			add_child(enemy)
			enemy.global_position = spawn_pos
			enemy._safe_look_at(origin)
			enemy.activate()
			enemy.destroyed.connect(_on_kamikaze_destroyed.bind(enemy))
		_kamikaze_wave_count += 1
		print("[KAMIKAZE] wave spawn: ", enemy.name, " at ", spawn_pos,
				" dist=", roundf(best_dist))
	var warning := _txt("УВАГА! ВОРОЖИЙ ПЕРЕХОПЛЮВАЧ В СЕКТОРІ!",
			"WARNING! ENEMY INTERCEPTOR IN SECTOR!")
	_set_flash(warning)
	_play_radio_callout(warning, false)


func _on_kamikaze_destroyed(points: int, unit: Node = null) -> void:
	if not is_inside_tree() or not _credit_destruction(unit):
		return
	var valid_unit := unit != null and is_instance_valid(unit)
	var is_primary: bool = (unit.get("is_primary_target") == true) if valid_unit else false
	var hit_player: bool = (unit.get("impacted_player") == true) if valid_unit else false
	if hit_player:
		_set_flash(_txt("ВОРОЖИЙ ПЕРЕХОПЛЮВАЧ АТАКУВАВ!", "ENEMY INTERCEPTOR IMPACT!"))
		if is_primary:
			var kc_hit := _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active()
			_advance_phase_after_kill(true, kc_hit and _mission_targets_destroyed >= _mission_targets_total)
		return
	_score += points
	_kills["INTERCEPTOR"] = int(_kills.get("INTERCEPTOR", 0)) + 1
	CombatSfxScript.play_hitmarker(self, true)
	var strike_pos := Vector3.ZERO
	if valid_unit and unit is Node3D and (unit as Node3D).is_inside_tree():
		var upos := (unit as Node3D).global_position
		if upos.is_finite():
			strike_pos = upos
			_last_strike_pos = strike_pos
	if not is_primary:
		_set_flash(_txt("ВОРОЖИЙ ПЕРЕХОПЛЮВАЧ ЗБИТО +%d" % points,
				"ENEMY INTERCEPTOR DOWN +%d" % points))
		_try_auto_refill_ammo()
		_register_kill_streak()
		return
	_set_flash(_txt("ВОРОЖИЙ ПЕРЕХОПЛЮВАЧ ЗБИТО", "ENEMY INTERCEPTOR DOWN") + " %d/%d" % [
			_mission_targets_destroyed, _mission_targets_total])
	_try_auto_refill_ammo()
	_register_kill_streak()
	var want_kc := valid_unit and (not _has_mounted_weapon() or _mission_targets_destroyed >= _mission_targets_total)
	if want_kc:
		call_deferred("_maybe_trigger_kill_cam", strike_pos, true)
	var kc_active := (want_kc and _can_trigger_kill_cam()) or (_kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active())
	_advance_phase_after_kill(true, kc_active and _mission_targets_destroyed >= _mission_targets_total)


func _special_ground_point(x: float, z: float) -> Vector3:
	var px := clampf(x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	var pz := clampf(z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	if not frontline_map.is_empty():
		if not _is_ground_spot_clear(px, pz):
			var dry := _find_dry_spot(px, pz)
			px = dry.x
			pz = dry.y
		var gy := _terrain_height_at(px, pz)
		return Vector3(px, gy + 0.05, pz)
	return Vector3(px, _find_ground_y(px, pz) + 0.05, pz)


func _spawn_special_beacon(pos: Vector3, text: String, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SpecialBeacon_%d" % _special_beacons.size()
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.5
	torus.outer_radius = 5.2
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.4
	ring.material_override = mat
	ring.position.y = 0.12
	root.add_child(ring)
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	# Objective beams used to be 18 m tall and 0.7 m wide, which filled the
	# whole screen like a giant green wall in the convoy mission.  Keep a slim
	# navigation column that marks the point without obscuring the scene.
	cylinder.top_radius = 0.16
	cylinder.bottom_radius = 0.16
	cylinder.height = 6.0
	beam.mesh = cylinder
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(color.r, color.g, color.b, 0.10)
	beam_mat.emission_enabled = true
	beam_mat.emission = color
	beam_mat.emission_energy_multiplier = 0.55
	beam.material_override = beam_mat
	beam.position.y = 3.0
	root.add_child(beam)
	var label := Label3D.new()
	label.text = text
	var beacon_font := VoltThemeScript.font_display()
	if beacon_font != null:
		label.font = beacon_font
	label.font_size = 38
	label.outline_size = 10
	label.outline_modulate = Color(0.03, 0.03, 0.035, 0.96)
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.012
	label.position.y = 4.2
	root.add_child(label)
	add_child(root)
	root.global_position = pos
	_special_beacons.append(root)
	return root


func _spawn_special_pickup_marker(pos: Vector3, pilot: bool) -> Node3D:
	var root := Node3D.new()
	var mesh_instance := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	if pilot:
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.22
		capsule.height = 0.78
		mesh_instance.mesh = capsule
		mesh_instance.position.y = 0.40
		material.albedo_color = Color(0.92, 0.48, 0.18)
		material.roughness = 0.55
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 0.62, 0.9)
		mesh_instance.mesh = box
		mesh_instance.position.y = 0.32
		material.albedo_color = Color(0.32, 0.38, 0.22)
		material.roughness = 0.8
	mesh_instance.material_override = material
	root.add_child(mesh_instance)
	if not pilot:
		# Simple dark straps make the crate read as cargo rather than a cube.
		for offset_value in [-0.28, 0.28]:
			var offset: float = offset_value
			var strap := MeshInstance3D.new()
			var strap_mesh := BoxMesh.new()
			strap_mesh.size = Vector3(0.94, 0.05, 0.12)
			strap.mesh = strap_mesh
			strap.position = Vector3(0.0, 0.64, offset)
			var strap_mat := StandardMaterial3D.new()
			strap_mat.albedo_color = Color(0.08, 0.07, 0.06)
			strap.material_override = strap_mat
			root.add_child(strap)
	add_child(root)
	root.global_position = pos
	return root


func _add_special_zone(pos: Vector3, radius: float, hold: float, label: String) -> void:
	var ground := _special_ground_point(pos.x, pos.z)
	var beacon := _spawn_special_beacon(ground, label, VoltThemeScript.YELLOW)
	_special_zones.append({
		"pos": ground, "radius": radius, "hold": hold,
		"label": label, "beacon": beacon,
	})


func _spawn_special_guards(spots: Array, count_as_primary: bool = false,
		variant: String = "") -> void:
	var active_spots: Array = spots.duplicate()
	if Global.difficulty == Global.Difficulty.RECRUIT and active_spots.size() >= 2:
		active_spots.resize(active_spots.size() - 1)
	elif Global.difficulty == Global.Difficulty.ACE and not active_spots.is_empty():
		var base_p: Vector3 = active_spots[0]
		active_spots.append(base_p + Vector3(18.0, 0.0, -14.0))
	for idx in range(active_spots.size()):
		var p: Vector3 = active_spots[idx]
		var ang := float(idx) * 1.15 + randf_range(-0.4, 0.4)
		var axis := Vector3(cos(ang), 0.0, sin(ang))
		var p_dist := randf_range(12.0, 22.0)
		var p_spd := randf_range(1.65, 2.35)
		_add_mission_infantry(p, axis, p_dist, p_spd,
				count_as_primary, variant)


func _add_aa_gun(pos: Vector3, count_as_primary: bool = false) -> Node3D:
	if _offset_targets:
		pos += _mission_offset
	pos = _clamp_ground_vec3(pos)
	if not frontline_map.is_empty() and not _is_ground_spot_clear(pos.x, pos.z):
		var dry := _find_dry_spot(pos.x, pos.z)
		pos.x = dry.x
		pos.z = dry.y
	var safe := _ensure_enemy_xz_clearance(Vector2(pos.x, pos.z), 110.0, MAP_GROUND_SAFE - 14.0, false)
	var spread_aa := _spread_away_from_existing(safe, 12.0, 20.0, 35.0, MAP_GROUND_SAFE - 14.0)
	pos.x = spread_aa.x
	pos.z = spread_aa.y
	pos = _open_aa_start(pos)
	pos.y = _find_ground_y(pos.x, pos.z)
	var gun: Node3D = AAGunScript.new()
	add_child(gun)
	gun.global_position = pos
	_register_objective(gun, count_as_primary)
	gun.destroyed.connect(_on_aa_gun_destroyed.bind(gun))
	_aa_guns.append(gun)
	return gun


func _on_aa_gun_destroyed(points: int, gun: Node3D = null) -> void:
	if not _credit_destruction(gun):
		return
	_kills["AA"] = int(_kills.get("AA", 0)) + 1
	_score += points
	var combat := get_node_or_null("CombatSystem")
	if combat != null and combat.has_method("add_bonus_score"):
		combat.call("add_bonus_score", points,
				_txt("ЗЕНІТНУ УСТАНОВКУ ЗНИЩЕНО", "AA EMPLACEMENT DESTROYED"))
	if Global.play_mode == Global.PlayMode.COMBAT:
		var drone := get_node_or_null("Drone") as Node3D
		var impact_pos := gun.global_position if (gun != null and is_instance_valid(gun)) \
				else (drone.global_position if drone != null else Vector3.ZERO)
		_last_strike_pos = impact_pos
		if not _has_mounted_weapon() or _mission_targets_destroyed >= _mission_targets_total:
			call_deferred("_maybe_trigger_kill_cam", impact_pos, true)
	CombatSfxScript.play_hitmarker(self, true)
	_set_flash("%s +%d" % [_txt("Зенітка", "AA Gun"), points])
	_try_auto_refill_ammo()
	_register_kill_streak()
	if gun.get_meta("is_primary_target", false):
		_advance_phase_after_kill(true, false)


func _on_vehicle_mobility_kill(_vehicle: Node3D) -> void:
	Haptics.trigger_ui_tap()
	CombatSfxScript.play_hitmarker(self, false)
	_set_flash(_txt("ХІД ЗБИТО! ЦІЛЬ ЗНЕРУХОМЛЕНО — ДОБИВАЙТЕ!",
			"MOBILITY KILL! TARGET IMMOBILIZED — FINISH IT!"))


func _spawn_special_strike(ew_breach: bool) -> void:
	var sam_route := [
		Vector3(-60.0, 0.0, 10.0), Vector3(60.0, 0.0, 10.0),
		Vector3(60.0, 0.0, -70.0), Vector3(-60.0, 0.0, -70.0),
	]
	_add_vehicle(Vehicle.Kind.SAM, sam_route, 4.5, true, true)
	var bmp_route := [
		Vector3(85.0, 0.0, 30.0), Vector3(-85.0, 0.0, 30.0),
		Vector3(-85.0, 0.0, -35.0), Vector3(85.0, 0.0, -35.0),
	]
	_add_vehicle(Vehicle.Kind.BMP, bmp_route, 8.8, true, true)
	_spawn_special_guards([
		Vector3(-25.0, 0.0, 65.0), Vector3(28.0, 0.0, 45.0),
	], false, "spetsnaz" if ew_breach else "")
	_add_aa_gun(Vector3(-42.0, 0.0, -18.0), false)
	if ew_breach:
		_spawn_special_guards([Vector3(0.0, 0.0, -45.0)], false, "spetsnaz")
		_add_aa_gun(Vector3(46.0, 0.0, -52.0), false)


func _spawn_special_rear_convoy() -> void:
	var btr_route := [
		Vector3(-92.0, 0.0, 32.0), Vector3(88.0, 0.0, -32.0),
		Vector3(72.0, 0.0, -82.0), Vector3(-92.0, 0.0, -24.0),
	]
	_add_vehicle(Vehicle.Kind.APC, btr_route, 8.6, true, true, 0.0, true, "btr8")
	var mtsm_route := [
		Vector3(78.0, 0.0, -18.0), Vector3(-78.0, 0.0, 22.0),
		Vector3(-78.0, 0.0, -64.0), Vector3(78.0, 0.0, -64.0),
	]
	_add_vehicle(Vehicle.Kind.APC, mtsm_route, 6.6, true, true, 0.0, true, "mtsm")
	var ural_route := [
		Vector3(-72.0, 0.0, -52.0), Vector3(72.0, 0.0, 14.0),
		Vector3(86.0, 0.0, -44.0),
	]
	_add_vehicle(Vehicle.Kind.TRUCK, ural_route, 7.4, true, false, 0.0, true, "ural")
	_spawn_special_guards([
		Vector3(-38.0, 0.0, 28.0), Vector3(40.0, 0.0, -48.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(0.0, 0.0, -36.0), false)


func _spawn_special_oreshnik(deep_strike: bool) -> void:
	var oreshnik_route := [
		Vector3(-52.0, 0.0, -45.0), Vector3(52.0, 0.0, -45.0),
		Vector3(52.0, 0.0, -95.0), Vector3(-52.0, 0.0, -95.0),
	]
	_add_vehicle(Vehicle.Kind.SAM, oreshnik_route, 3.4 if deep_strike else 3.2,
			true, true, 0.0, true, "oreshnik")
	var btr_route := [
		Vector3(-78.0, 0.0, 18.0), Vector3(78.0, 0.0, 18.0),
		Vector3(78.0, 0.0, -28.0), Vector3(-78.0, 0.0, -28.0),
	]
	_add_vehicle(Vehicle.Kind.APC, btr_route, 9.0 if deep_strike else 8.4,
			true, true, 0.0, true, "btr8")
	_add_aa_gun(Vector3(-48.0, 0.0, -28.0), false)
	if deep_strike:
		var sam_route := [
			Vector3(-68.0, 0.0, -10.0), Vector3(68.0, 0.0, -10.0),
			Vector3(68.0, 0.0, -78.0), Vector3(-68.0, 0.0, -78.0),
		]
		_add_vehicle(Vehicle.Kind.SAM, sam_route, 4.5, true, true)
		var mtsm_route := [
			Vector3(82.0, 0.0, 28.0), Vector3(-82.0, 0.0, 28.0),
			Vector3(-82.0, 0.0, -56.0), Vector3(82.0, 0.0, -56.0),
		]
		_add_vehicle(Vehicle.Kind.APC, mtsm_route, 6.8, true, true, 0.0, true, "mtsm")
		_spawn_special_guards([
			Vector3(-28.0, 0.0, 35.0), Vector3(32.0, 0.0, -45.0),
		], true, "spetsnaz")
		_add_aa_gun(Vector3(44.0, 0.0, -68.0), false)
	else:
		var ural_route := [
			Vector3(-45.0, 0.0, -15.0), Vector3(45.0, 0.0, -65.0),
		]
		_add_vehicle(Vehicle.Kind.TRUCK, ural_route, 6.8, true, false, 0.0, true, "ural")
		_spawn_special_guards([
			Vector3(-32.0, 0.0, -25.0), Vector3(36.0, 0.0, -58.0),
		], false, "spetsnaz")


func _setup_special_escort() -> void:
	var route: Array[Vector3] = []
	if frontline_map == "airport":
		# Pick wide unobstructed DAP apron / runway corridors using live colliders.
		var candidates := [
			[Vector2(-400.0, -663.0), Vector2(400.0, -663.0)],
			[Vector2(-520.0, -675.0), Vector2(520.0, -675.0)],
			[Vector2(-350.0, -560.0), Vector2(-340.0, -140.0)],
		]
		for pair in candidates:
			var a: Vector2 = pair[0]
			var b: Vector2 = pair[1]
			var planned := GroundRoutePlanner.plan(self,
					_special_ground_point(a.x, a.y),
					_special_ground_point(b.x, b.y), 11.0, MAP_GROUND_SAFE - 12.0)
			if planned.size() >= 2:
				route = planned
				break
		if route.is_empty():
			push_warning("[Airport] no clear convoy corridor found; using central apron fallback")
			route = [
				_special_ground_point(-240.0, -255.0), _special_ground_point(-100.0, -250.0),
				_special_ground_point(40.0, -245.0), _special_ground_point(160.0, -240.0),
			]
		_reserved_ground_route = route
	else:
		var raw_pts: Array = []
		match frontline_map:
			"promzona_plavni":
				# Extended dikes across the 3x Promzona/Plavni arena.
				raw_pts = [Vector2(-110.0, 520.0), Vector2(-110.0, 240.0), Vector2(-110.0, 10.0),
					Vector2(-110.0, -560.0), Vector2(110.0, -560.0),
					Vector2(110.0, 10.0), Vector2(110.0, 520.0)]
			"village":
				raw_pts = [Vector2(-115.0, -22.0), Vector2(-65.0, -17.0), Vector2(-20.0, -10.0), Vector2(45.0, -16.0), Vector2(115.0, -18.0)]
			"industrial":
				raw_pts = [Vector2(-115.0, -24.0), Vector2(-65.0, -29.0), Vector2(-16.0, -34.0), Vector2(52.0, -29.0), Vector2(115.0, -26.0)]
			"wetlands":
				raw_pts = [Vector2(-128.0, 70.0), Vector2(-108.0, 12.0), Vector2(-42.0, -18.0), Vector2(54.0, -8.0), Vector2(124.0, 20.0)]
			"lis_forest_freestyle":
				# Western ridge, clear of the river centreline at every Z.
				raw_pts = [Vector2(-220.0, -230.0), Vector2(-210.0, -120.0),
					Vector2(-200.0, 0.0), Vector2(-210.0, 120.0), Vector2(-220.0, 230.0)]
			_:
				raw_pts = [Vector2(-95.0, 122.0), Vector2(-40.0, 96.0), Vector2(22.0, 42.0), Vector2(56.0, -28.0), Vector2(64.0, -110.0)]
		var raw_route: Array = []
		for p2 in raw_pts:
			var v2: Vector2 = p2
			raw_route.append(_special_ground_point(v2.x, v2.y))
		if not frontline_map.is_empty():
			raw_route = _sanitize_ground_waypoints(raw_route, false)
		for wp in raw_route:
			var v: Vector3 = wp as Vector3
			route.append(_special_ground_point(v.x, v.z))
		# Authored routes only pin the corners.  On village/wetlands the segment
		# between two dry corners can still cross a pond, where the truck used
		# to stop forever.  Densify with dry waypoints every ~18 m.
		if not frontline_map.is_empty():
			var dense: Array[Vector3] = []
			for i in range(route.size() - 1):
				var a: Vector3 = route[i]
				var b: Vector3 = route[i + 1]
				dense.append(a)
				var steps := maxi(1, int(ceil(a.distance_to(b) / 18.0)))
				for s in range(1, steps):
					var p := a.lerp(b, float(s) / float(steps))
					var dry := _find_dry_spot(p.x, p.z)
					dense.append(_special_ground_point(dry.x, dry.y))
			if not route.is_empty():
				dense.append(route[route.size() - 1])
			route = dense
	var vehicle := VEHICLE.new()
	vehicle.kind = Vehicle.Kind.TRUCK
	vehicle.hostile = false
	vehicle.track_drone = false
	# The planned airport corridor is much longer than the 230 m village route.
	# Keep the crossing duration in the same 1-2 minute band as other maps.
	vehicle.move_speed = 11.0 if (frontline_map == "airport" \
			or frontline_map == "lis_forest_freestyle") else 8.0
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
	if frontline_map == "airport" or frontline_map == "lis_forest_freestyle":
		# Spread the ambush along the planned corridor; the old centre-map
		# guards never even saw the truck on the 900 m arena.
		var guard_spots: Array = []
		for t in [0.28, 0.55, 0.82]:
			var p := _point_on_route(route, float(t))
			var side := Vector3(-(route[1].z - route[0].z), 0.0,
					route[1].x - route[0].x).normalized()
			guard_spots.append(p + side * 26.0)
		_spawn_special_guards(guard_spots)
		var ambush := _point_on_route(route, 0.72)
		if frontline_map == "airport":
			ambush.z += 42.0
		_add_vehicle(Vehicle.Kind.APC, [ambush, ambush + Vector3(42.0, 0.0, 18.0)],
				5.5, true, false, 0.0, false, "btr8")
	else:
		if frontline_map == "promzona_plavni":
			_spawn_special_guards([
				Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, -130.0),
				Vector3(42.0, 0.0, 115.0),
			])
			var promzona_ambush := _sanitize_ground_waypoints([
				Vector3(-110.0, 0.0, 80.0), Vector3(-110.0, 0.0, 140.0),
			])
			_add_vehicle(Vehicle.Kind.APC, promzona_ambush, 5.5, true, false, 0.0, false, "btr8")
		else:
			_spawn_special_guards([
				Vector3(-35.0, 0.0, 18.0), Vector3(24.0, 0.0, 16.0),
				Vector3(82.0, 0.0, -42.0),
			])
			var ambush_route := _sanitize_ground_waypoints([
				Vector3(24.0, 0.0, -48.0), Vector3(68.0, 0.0, -42.0),
			])
			_add_vehicle(Vehicle.Kind.APC, ambush_route, 5.5, true, false, 0.0, false, "btr8")


func _point_on_route(route: Array[Vector3], t: float) -> Vector3:
	if route.is_empty():
		return Vector3.ZERO
	var total := 0.0
	for i in range(1, route.size()):
		total += Vector2(route[i].x - route[i - 1].x,
				route[i].z - route[i - 1].z).length()
	if total < 0.01:
		return route[0]
	var wanted := clampf(t, 0.0, 1.0) * total
	var walked := 0.0
	for i in range(1, route.size()):
		var a := route[i - 1]
		var b := route[i]
		var leg := Vector2(b.x - a.x, b.z - a.z).length()
		if walked + leg >= wanted or i == route.size() - 1:
			var f := 0.0 if leg < 0.01 else clampf((wanted - walked) / leg, 0.0, 1.0)
			return a.lerp(b, f)
		walked += leg
	return route[route.size() - 1]


## Promzona/Plavni special-operation payloads.  Every zone, guard, vehicle
## route and extraction point below sits on a dry dike, bridge deck, yard road
## or the flat training strip; none crosses open canal/marsh water.
func _spawn_promzona_special_mission(mission_id: int) -> void:
	match mission_id:
		1:
			_add_special_zone(Vector3(-110.0, 0.0, 165.0), 34.0, 2.0, "РОЗВІДКА 1/3")
			_add_special_zone(Vector3(42.0, 0.0, 115.0), 34.0, 2.0, "РОЗВІДКА 2/3")
			_add_special_zone(Vector3(110.0, 0.0, -130.0), 34.0, 2.0, "РОЗВІДКА 3/3")
			_spawn_special_guards([
				Vector3(-110.0, 0.0, 145.0), Vector3(42.0, 0.0, 115.0),
				Vector3(110.0, 0.0, -130.0),
			])
		2:
			_setup_special_escort()
		3:
			_add_special_zone(Vector3(42.0, 0.0, 115.0), 30.0, 3.0, "ЕВАКУАЦІЯ · ПІЛОТ")
			_add_special_zone(Vector3(-110.0, 0.0, 220.0), 42.0, 3.0, "ЕВАКУАЦІЯ · БАЗА")
			_special_pickup_prop = _spawn_special_pickup_marker(
					_special_zones[0]["pos"], true)
			_spawn_special_guards([
				Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, -130.0),
			])
		4:
			_add_special_zone(Vector3(-110.0, 0.0, 145.0), 30.0, 2.0, "ВАНТАЖ · ЗАБРАТИ")
			_add_special_zone(Vector3(42.0, 0.0, 115.0), 32.0, 2.0, "ВАНТАЖ · ДОСТАВИТИ")
			_special_pickup_prop = _spawn_special_pickup_marker(
					_special_zones[0]["pos"], false)
			_spawn_special_guards([
				Vector3(110.0, 0.0, -130.0), Vector3(-110.0, 0.0, 165.0),
			])
		5:
			_spawn_promzona_strike(false)
		6:
			_spawn_promzona_strike(true)
		7:
			_spawn_promzona_rear_convoy()
		8:
			_spawn_promzona_oreshnik(false)
		9:
			_spawn_promzona_oreshnik(true)
		10:
			_spawn_special_missile_intercept()
		11:
			_setup_special_dual_escort()
		12:
			_setup_promzona_dawn_defense()
		13:
			_spawn_promzona_sar_landing()


func _spawn_promzona_strike(ew_breach: bool) -> void:
	_add_vehicle(Vehicle.Kind.SAM, [
		Vector3(-110.0, 0.0, -40.0), Vector3(-110.0, 0.0, -120.0),
	], 4.5, true, true)
	_add_vehicle(Vehicle.Kind.BMP, [
		Vector3(110.0, 0.0, 60.0), Vector3(110.0, 0.0, 160.0),
	], 8.8, true, true)
	_spawn_special_guards([
		Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, -130.0),
	], false, "spetsnaz" if ew_breach else "")
	_add_aa_gun(Vector3(42.0, 0.0, 115.0), false)
	if ew_breach:
		_spawn_special_guards([Vector3(42.0, 0.0, 115.0)], false, "spetsnaz")
		_add_aa_gun(Vector3(-110.0, 0.0, 145.0), false)


func _spawn_promzona_rear_convoy() -> void:
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(-110.0, 0.0, 180.0), Vector3(-110.0, 0.0, -120.0),
	], 8.6, true, true, 0.0, true, "btr8")
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(110.0, 0.0, -140.0), Vector3(110.0, 0.0, 190.0),
	], 6.6, true, true, 0.0, true, "mtsm")
	_add_vehicle(Vehicle.Kind.TRUCK, [
		Vector3(-225.0, 0.0, -150.0), Vector3(-225.0, 0.0, 200.0),
	], 7.4, true, false, 0.0, true, "ural")
	_spawn_special_guards([
		Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, -130.0),
		Vector3(42.0, 0.0, 115.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(42.0, 0.0, 115.0), false)


func _spawn_promzona_oreshnik(deep_strike: bool) -> void:
	_add_vehicle(Vehicle.Kind.SAM, [
		Vector3(-150.0, 0.0, -180.0), Vector3(-60.0, 0.0, -180.0),
		Vector3(-60.0, 0.0, -100.0), Vector3(-150.0, 0.0, -100.0),
	], 3.4 if deep_strike else 3.2, true, true, 0.0, true, "oreshnik")
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(110.0, 0.0, -140.0), Vector3(110.0, 0.0, 160.0),
	], 9.0 if deep_strike else 8.4, true, true, 0.0, true, "btr8")
	_spawn_special_guards([
		Vector3(-110.0, 0.0, 165.0), Vector3(42.0, 0.0, 115.0),
	], false, "spetsnaz" if deep_strike else "")
	_add_aa_gun(Vector3(-110.0, 0.0, 145.0), false)
	if deep_strike:
		_add_vehicle(Vehicle.Kind.SAM, [
			Vector3(150.0, 0.0, -230.0), Vector3(150.0, 0.0, -140.0),
		], 4.5, true, true)
		_add_vehicle(Vehicle.Kind.APC, [
			Vector3(-110.0, 0.0, -180.0), Vector3(-110.0, 0.0, -80.0),
		], 6.8, true, true, 0.0, true, "mtsm")
		_spawn_special_guards([Vector3(110.0, 0.0, -130.0)], true, "spetsnaz")
		_add_aa_gun(Vector3(42.0, 0.0, 115.0), false)


func _setup_promzona_dawn_defense() -> void:
	_dawn_defense_pos = _special_ground_point(0.0, 200.0)
	_dawn_defense_beacon = _spawn_special_beacon(_dawn_defense_pos,
			"ОПОРНИЙ ПУНКТ", Color(0.95, 0.76, 0.28))
	var bmp_route := [
		_special_ground_point(-110.0, 160.0),
		_special_ground_point(-110.0, 80.0),
	]
	_add_vehicle(Vehicle.Kind.BMP, bmp_route, 7.2, true, true)
	var apc_route := [
		_special_ground_point(110.0, 160.0),
		_special_ground_point(110.0, 80.0),
	]
	_add_vehicle(Vehicle.Kind.APC, apc_route, 7.8, true, true, 0.0, true, "btr8")
	if Global.difficulty == Global.Difficulty.ACE:
		var tank_route := [
			_special_ground_point(-225.0, 150.0),
			_special_ground_point(-225.0, 80.0),
		]
		_add_vehicle(Vehicle.Kind.TANK, tank_route, 5.4, true, true)
	_spawn_special_guards([
		Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, 130.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(-110.0, 0.0, 80.0), false)


func _spawn_promzona_sar_landing() -> void:
	_add_special_zone(Vector3(42.0, 0.0, 115.0), 32.0, 2.5, "РЯТУВАЛЬНА ЗОНА · ПОСАДКА")
	_add_special_zone(Vector3(-110.0, 0.0, 220.0), 38.0, 2.5, "БАЗА · ПОСАДКА")
	_special_pickup_prop = _spawn_special_pickup_marker(
			_special_zones[0]["pos"], true)
	_spawn_special_guards([
		Vector3(-110.0, 0.0, 165.0), Vector3(110.0, 0.0, -130.0),
	], false)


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
	_special_extract_point = _special_ground_point(10.0, 145.0)
	if frontline_map == "promzona_plavni":
		_special_extract_point = _special_ground_point(-110.0, 220.0)
	_special_extract_beacon = null
	_special_pickup_prop = null
	_offset_targets = false
	_intercept_wave = 0
	_intercept_timer = 0.0
	_intercept_warned = false
	_intercept_leaks = 0
	_intercept_missiles.clear()

	if frontline_map == "promzona_plavni":
		_spawn_promzona_special_mission(mission_id)
		if mission_id >= 5 and mission_id <= 10:
			_special_extract_beacon = _spawn_special_beacon(_special_extract_point,
					_txt("ВИХІД · БАЗА", "EXFIL · BASE"), Color(0.35, 0.95, 0.75))
			_special_extract_beacon.visible = false
		print("[BigLevel] spawned Special Operation %d (%s), targets=%d" % [
			mission_id, Global.get_special_mission_name(mission_id), _mission_targets_total
		])
		return

	match mission_id:
		1:
			_add_special_zone(Vector3(-55.0, 0.0, 110.0), 34.0, 2.0, "РОЗВІДКА 1/3")
			_add_special_zone(Vector3(45.0, 0.0, 35.0), 34.0, 2.0, "РОЗВІДКА 2/3")
			_add_special_zone(Vector3(-35.0, 0.0, -70.0), 34.0, 2.0, "РОЗВІДКА 3/3")
			_spawn_special_guards([
				Vector3(-20.0, 0.0, 95.0), Vector3(35.0, 0.0, 20.0),
				Vector3(-20.0, 0.0, -55.0),
			])
		2:
			_setup_special_escort()
		3:
			_add_special_zone(Vector3(75.0, 0.0, -55.0), 30.0, 3.0, "ЕВАКУАЦІЯ · ПІЛОТ")
			_add_special_zone(Vector3(10.0, 0.0, 145.0), 42.0, 3.0, "ЕВАКУАЦІЯ · БАЗА")
			_special_pickup_prop = _spawn_special_pickup_marker(
					_special_zones[0]["pos"], true)
			_spawn_special_guards([
				Vector3(30.0, 0.0, -30.0), Vector3(95.0, 0.0, -75.0),
			])
		4:
			_add_special_zone(Vector3(-75.0, 0.0, 50.0), 30.0, 2.0, "ВАНТАЖ · ЗАБРАТИ")
			_add_special_zone(Vector3(75.0, 0.0, -80.0), 32.0, 2.0, "ВАНТАЖ · ДОСТАВИТИ")
			_special_pickup_prop = _spawn_special_pickup_marker(
					_special_zones[0]["pos"], false)
			_spawn_special_guards([
				Vector3(-40.0, 0.0, 20.0), Vector3(40.0, 0.0, -45.0),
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
		14:
			_setup_special_recon_strike()

	if mission_id >= 5 and mission_id <= 10:
		_special_extract_beacon = _spawn_special_beacon(_special_extract_point,
				_txt("ВИХІД · БАЗА", "EXFIL · BASE"), Color(0.35, 0.95, 0.75))
		_special_extract_beacon.visible = false

	print("[BigLevel] spawned Special Operation %d (%s), targets=%d" % [
		mission_id, Global.get_special_mission_name(mission_id), _mission_targets_total
	])


# ------------------------------------------------ special op 10: missile waves
## Cruise missiles cross the whole arena in four announced waves.  A missile
## that reaches the defended (east) edge is a "leak": it resolves as a lost
## target (no score) and four leaks fail the sortie.  Every shootdown still
## flows through the usual vehicle.destroyed -> cinematic destruction path.
func _spawn_special_missile_intercept() -> void:
	var total := 0
	for n in MISSILE_WAVE_COUNTS:
		total += int(n)
	_mission_targets_total = total
	_intercept_wave = 0
	_intercept_timer = MISSILE_FIRST_WAVE_DELAY
	_intercept_warned = false
	_intercept_leaks = 0
	_intercept_missiles.clear()
	_set_missile_warning("")
	# No HQ line here: this runs while the level is being built, before ARM,
	# and would double up with the start-up and wave-warning callouts.


func _spawn_intercept_target(edge: float, lane: float, goal_lane: float, half_width: float,
		altitude: float, speed: float) -> void:
	# Keep breach detection on the same route that Vehicle.set_waypoints flies.
	edge = minf(edge, MAP_AIR_SAFE - 20.0)
	var pad := get_node_or_null("Respawn") as Node3D
	if pad != null and frontline_map in ["airport", "ruins", "lis_forest_freestyle"]:
		# A fresh sortie must be able to reach the crossing before the missile.
		# Preserve random lanes, allowing 5 s for launch and a 15 m/s approach.
		var center := pad.global_position.z
		var span := minf(200.0, half_width)
		lane = clampf(center + lane * span / half_width, -half_width, half_width)
		goal_lane = clampf(center + goal_lane * span / half_width, -half_width, half_width)
		var lateral := maxf(absf(lane - center), absf(goal_lane - center))
		var approach := Vector2(lateral, altitude + 20.0).length() / 15.0 + 5.0
		speed = minf(speed, (pad.global_position.x + edge) / approach)
	var start := Vector3(-edge, 0.0, lane)
	var goal := Vector3(edge, 0.0, goal_lane)
	var missile := _add_vehicle(Vehicle.Kind.SHAHED, [start, goal], speed,
			false, false, altitude, true, "cruise_missile")
	if missile == null:
		_special_fail(_txt("ПОМИЛКА ЗАПУСКУ ХВИЛІ", "WAVE SPAWN FAILED"))
		return
	var beacon := missile.get_node_or_null("FriendlyConvoyBeacon")
	if beacon != null:
		beacon.queue_free()
	missile.set_meta("intercept_target", true)
	_intercept_missiles.append({
		"vehicle": missile, "goal": goal, "start": start,
		"speed": speed, "spawned": _mission_time,
	})


func _spawn_missile_wave() -> void:
	var count: int = MISSILE_WAVE_COUNTS[_intercept_wave]
	var wave_no := _intercept_wave + 1
	# Масштабуємо коридор під розмір карти: на аеропорті (430 м) ракети
	# перетинають усе поле, а не вибухають посередині, як на 152 м арені.
	var arena_scale := clampf(MAP_GROUND_SAFE / MISSILE_ARENA_REF, 1.0, 3.0)
	var lane_half := MISSILE_LANE_HALF * arena_scale
	var edge_x := MAP_GROUND_SAFE - 20.0
	var lane_step := (lane_half * 2.0) / maxf(float(count) - 1.0, 1.0)
	for i in range(count):
		# Single-missile waves arrive from a random lane so the defence must
		# keep scanning the whole front instead of camping one approach.
		var lane := randf_range(-lane_half, lane_half) if count == 1 \
				else -lane_half + lane_step * float(i) + randf_range(-7.0, 7.0)
		var goal_lane := clampf(lane + randf_range(-10.0, 10.0),
				-lane_half, lane_half)
		var altitude := randf_range(MISSILE_ALTITUDE.x, MISSILE_ALTITUDE.y) * arena_scale
		if arena_scale > 1.5:
			# Airport hangars and wrecks reach ~56 m.  Cruise above them so a
			# missile cannot clip geometry or vanish behind a roof.
			altitude = clampf(maxf(altitude, MISSILE_MIN_BIG_MAP_ALT), 20.0, 115.0)
		var speed := randf_range(MISSILE_SPEED.x, MISSILE_SPEED.y) * arena_scale \
				* Global.get_difficulty_missile_speed_scale()
		speed = maxf(speed, 26.0 if arena_scale > 1.5 else 10.5)
		_spawn_intercept_target(edge_x, lane, goal_lane, lane_half, altitude, speed)
	_intercept_wave += 1
	_set_flash(_txt("ХВИЛЯ %d — РАКЕТИ В ПОВІТРІ!" % wave_no,
			"WAVE %d — MISSILES AIRBORNE!" % wave_no))
	_play_alert("incoming")
	# Хвилі не озвучуються голосом — жінка вже говорила на початку місії.
	if Global.special_mission != 10:
		_play_radio_callout(_txt(
			"Попередження — хвиля %d, ракета в повітрі. Відкривайте вогонь!",
			"Warning — wave %d, missile airborne. Engage!") % [wave_no],
			true, "02")


func _update_missile_intercept(delta: float) -> void:
	if _mission_finished or not _mission_started:
		return
	# Prune dead missiles and resolve those that crossed the defended edge.
	var i := _intercept_missiles.size() - 1
	while i >= 0:
		var entry: Dictionary = _intercept_missiles[i]
		var missile := entry.get("vehicle") as Vehicle
		if missile == null or not is_instance_valid(missile) or missile.is_destroyed:
			_intercept_missiles.remove_at(i)
			i -= 1
			continue
		var goal: Vector3 = entry.get("goal", Vector3.ZERO)
		var start: Vector3 = entry.get("start", Vector3(-MAP_GROUND_SAFE, 0.0, 0.0))
		var route := goal - start
		route.y = 0.0
		var travelled := missile.global_position - start
		travelled.y = 0.0
		var progress := 0.0
		if route.length_squared() > 0.01:
			progress = travelled.dot(route) / route.length_squared()
		# Projection along the actual route (not a fixed x threshold) keeps the
		# breach check correct on the 900 m airport field.
		var passed := (progress >= 0.94 or missile.global_position.distance_to(
				Vector3(goal.x, missile.global_position.y, goal.z)) < 12.0) \
				and absf(missile.global_position.z - goal.z) < 45.0
		var expected := route.length() / maxf(float(entry.get("speed", 12.0)), 1.0)
		var timed_out := _mission_time - float(entry.get("spawned", 0.0)) > expected + 18.0
		if passed or timed_out:
			_intercept_missiles.remove_at(i)
			_missile_leak(missile, goal)
		i -= 1

	# Wave scheduler with an 8-second on-screen warning before each launch.
	if _intercept_wave >= MISSILE_WAVE_COUNTS.size():
		if _intercept_missiles.is_empty():
			_set_missile_warning("")
		return
	_intercept_timer -= delta
	if not _intercept_warned and _intercept_timer <= MISSILE_WARNING_LEAD:
		_intercept_warned = true
		_play_alert("sam_lock")
		# Попередження про хвилю лишається на екрані, але голос не дублюється.
		if Global.special_mission != 10:
			_play_radio_callout(_txt(
				"Увага! Хвиля %d — крилата ракета на підході через %d секунд.",
				"Attention! Wave %d — cruise missile inbound in %d seconds."
				) % [_intercept_wave + 1, int(ceilf(MISSILE_WARNING_LEAD))],
				true, "02")
	if _intercept_warned and _intercept_timer > 0.0:
		var secs := int(ceilf(_intercept_timer))
		_set_missile_warning(_txt(
			"⚠ ПОВІТРЯНА ТРИВОГА · ХВИЛЯ %d/%d · 1 РАКЕТА · СТАРТ ЧЕРЕЗ %ds · ПРОРИВИ %d/%d",
			"⚠ AIR RAID · WAVE %d/%d · 1 MISSILE · LAUNCH IN %ds · LEAKS %d/%d"
			) % [_intercept_wave + 1, MISSILE_WAVE_COUNTS.size(), secs,
					_intercept_leaks, MISSILE_MAX_LEAKS])
	elif not _intercept_warned:
		_set_missile_warning(_txt(
			"ППО ГОТОВА · ХВИЛЯ %d/%d · НАСТУПНА ЧЕРЕЗ %ds · ПРОРИВИ %d/%d",
			"DEFENCE READY · WAVE %d/%d · NEXT IN %ds · LEAKS %d/%d"
			) % [_intercept_wave + 1, MISSILE_WAVE_COUNTS.size(),
					int(ceilf(_intercept_timer)), _intercept_leaks, MISSILE_MAX_LEAKS], false)
	if _intercept_timer <= 0.0:
		_set_missile_warning("")
		_spawn_missile_wave()
		_intercept_timer = MISSILE_WAVE_INTERVAL
		_intercept_warned = false


## A missile got through: detonate at the defended edge, resolve the target
## without awarding player score and tighten the fail counter.
func _missile_leak(missile: Vehicle, goal: Vector3) -> void:
	if not is_instance_valid(missile):
		return
	var impact := Vector3(goal.x - 4.0, maxf(missile.global_position.y, 2.0), goal.z)
	ExplosionScript.spawn(self, impact, 15.0, 0.0)
	ExplosionScript.smoke_column(self, impact + Vector3.UP * 1.5, 18.0)
	CombatSfxScript.play_boom(self, impact, -2.0)
	missile.queue_free()
	_intercept_leaks += 1
	_set_flash(_txt("ПРОРИВ! РАКЕТА УРАЗИЛА ОБ'ЄКТ · %d/%d" % [
			_intercept_leaks, MISSILE_MAX_LEAKS],
			"BREACH! MISSILE HIT THE ASSET · %d/%d" % [
			_intercept_leaks, MISSILE_MAX_LEAKS]))
	_play_alert("lq_critical")
	if _intercept_leaks >= MISSILE_MAX_LEAKS:
		_special_fail(_txt("ОБОРОНУ ПРОРВАНО — ЗАВДАННЯ ПРОВАЛЕНО",
				"DEFENCE BREACHED — MISSION FAILED"))
	else:
		_check_combat_mission_complete()


## Dedicated, always-on-top wave banner (persists longer than _set_flash).
func _set_missile_warning(text: String, danger: bool = true) -> void:
	if _intercept_warning_label == null:
		return
	var translated := MenuUI.translate_text(text)
	if _intercept_warning_label.text == translated:
		return
	_intercept_warning_label.text = translated
	_intercept_warning_label.visible = not translated.is_empty()
	_intercept_warning_label.add_theme_color_override("font_color",
			Color(1.0, 0.28, 0.22) if danger else Color(1.0, 0.88, 0.35))


func _enter_special_extraction() -> void:
	if _special_extract_active or _mission_finished:
		return
	_special_extract_active = true
	_special_extract_hold = 0.0
	if _special_extract_beacon != null and is_instance_valid(_special_extract_beacon):
		_special_extract_beacon.visible = true
	_set_flash(_txt("ЦІЛІ ЗНИЩЕНО — ПОВЕРТАЙСЯ НА БАЗУ", "TARGETS DESTROYED — RTB"))
	_radio_beat_04_sent = true
	_play_radio_callout(
		_txt("Борт-01, ураження цілі зафіксовано камерою розвідника. Відмінна робота, повертайтесь на базу.",
			"Flight-01, target destruction verified by recon feed. Good effect on target, RTB."),
		true, "04")


func _update_special_mission(delta: float) -> void:
	if Global.special_mission <= 0 or _mission_finished:
		return
	if Global.special_mission == 10:
		_update_missile_intercept(delta)
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null:
		return
	if _special_extract_active:
		if drone.global_position.distance_to(_special_extract_point) <= 45.0:
			_special_extract_hold += delta
			if _special_extract_hold >= 3.0:
				_finish_special_success()
		else:
			_special_extract_hold = maxf(_special_extract_hold - delta * 2.0, 0.0)
		return
	if Global.special_mission == 2:
		_update_escort_mission(delta, drone)
		return
	if Global.special_mission == 11:
		_update_dual_escort_mission(delta, drone)
		return
	if Global.special_mission == 12:
		_update_dawn_defense_mission(delta)
		return
	if Global.special_mission == 13:
		_update_sar_landing_mission(delta, drone)
		return
	if Global.special_mission >= 5:
		return
	if _special_index >= _special_zones.size():
		_finish_special_success()
		return
	var zone: Dictionary = _special_zones[_special_index]
	var dist := drone.global_position.distance_to(zone["pos"])
	if dist <= float(zone["radius"]):
		_special_hold += delta
		if _special_hold >= float(zone["hold"]):
			_complete_special_zone()
	else:
		_special_hold = maxf(_special_hold - delta * 2.0, 0.0)


func _update_escort_mission(delta: float, drone: Drone) -> void:
	if _special_convoy == null or not is_instance_valid(_special_convoy):
		_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")
		return
	var max_leash := maxf(265.0, MAP_GROUND_SAFE * 0.85)
	var dist := drone.global_position.distance_to(_special_convoy.global_position)
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОНИ!", "STAY WITH THE CONVOY!"))
			_play_radio_callout(_txt("ТРИМАЙТЕСЬ БЛИЖЧЕ ДО КОЛОНИ",
					"KEEP CLOSER TO THE CONVOY"), true)
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
		if _special_convoy_far_timer < 1.0:
			_special_convoy_warned = false
	var convoy_dist := _special_convoy.global_position.distance_to(_special_convoy_dest)
	if convoy_dist < 55.0:
		_finish_special_success()
		return
	# The truck is kinematic: if a blocker or a bad nav segment stops it, the
	# old code could sit at the same spot until the mission timer expired.
	# Watch real displacement and force waypoint skips / a direct goal run.
	if _special_convoy_stall_anchor == Vector3.ZERO:
		_special_convoy_stall_anchor = _special_convoy.global_position
	if _special_convoy.global_position.distance_to(_special_convoy_stall_anchor) < 0.35:
		_special_convoy_stall += delta
	else:
		_special_convoy_stall_anchor = _special_convoy.global_position
		_special_convoy_stall = 0.0
	if _special_convoy_stall >= 4.0:
		_special_convoy_stall = 0.0
		_special_convoy_recoveries += 1
		_special_convoy.call("escort_emergency_advance")
		if _special_convoy_recoveries == 1:
			_set_flash(_txt("КОЛОНА ОБ'ЇЗДИТЬ ПЕРЕШКОДУ", "CONVOY BYPASSING OBSTACLE"))
		# Last-resort recovery: after four blocked attempts RE-PLAN around the
		# obstruction instead of teleporting the truck 30 m forward.  The old
		# placement made the convoy pop across the map and skipped the route the
		# player was escorting.  Replanning keeps movement continuous and keeps
		# the same arrival checkpoint.
		if _special_convoy_recoveries >= 4:
			_special_convoy_recoveries = 0
			var reroute := GroundRoutePlanner.plan(self,
					_special_convoy.global_position, _special_convoy_dest,
					10.0, MAP_GROUND_SAFE - 12.0)
			if reroute.size() >= 2:
				_special_convoy.call("set_waypoints", reroute)
				_reserved_ground_route = reroute
				_play_radio_callout(_txt("КОЛОНА ОБ'ЇЖДЖАЄ ПЕРЕШКОДУ — СУПРОВІД ТРИВАЄ",
						"CONVOY IS DETOURING — ESCORT CONTINUES"), true)
			else:
				_special_convoy.call("escort_emergency_advance")


func _complete_special_zone() -> void:
	var zone: Dictionary = _special_zones[_special_index]
	var beacon = zone.get("beacon", null)
	if beacon is Node3D and is_instance_valid(beacon):
		(beacon as Node3D).visible = false
	if _special_index == 0 and _special_pickup_prop != null \
			and is_instance_valid(_special_pickup_prop):
		_special_pickup_prop.visible = false
	_special_index += 1
	_special_hold = 0.0
	if _special_index >= _special_zones.size():
		_finish_special_success()
		return
	var next_zone: Dictionary = _special_zones[_special_index]
	var next_label := MenuUI.translate_text(str(next_zone["label"]))
	_set_flash(_txt("ЗОНУ ПРОЙДЕНО — ДАЛІ: %s", "ZONE CLEARED — NEXT: %s") % next_label)
	_play_radio_callout(_txt("ЗОНУ ПРОЙДЕНО — РУХАЙТЕСЬ ДАЛІ",
			"ZONE CLEARED — MOVE TO THE NEXT"), true)


func _finish_special_success() -> void:
	if _mission_finished:
		return
	for beacon in _special_beacons:
		if is_instance_valid(beacon):
			beacon.visible = false
	_play_radio_callout(_txt("ОПЕРАЦІЮ ВИКОНАНО — ГАРНА РОБОТА",
			"OPERATION COMPLETE — GOOD WORK"), true)
	_finish_mission(_txt("СПЕЦОПЕРАЦІЮ «%s» ВИКОНАНО!",
			"SPECIAL OPERATION ‘%s’ COMPLETE!") \
			% Global.get_special_mission_name(Global.special_mission), false)


func _special_fail(reason: String) -> void:
	if _mission_finished:
		return
	_play_radio_callout(_txt("ОПЕРАЦІЮ ПРОВАЛЕНО — ПОВЕРТАЙСЯ НА БАЗУ",
			"MISSION FAILED — RETURN TO BASE"), true)
	_finish_mission(reason, true)


func _on_escort_destroyed(_points: int) -> void:
	_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")


func _setup_special_dual_escort() -> void:
	_setup_special_escort()
	var route_b: Array[Vector3] = []
	if frontline_map == "airport":
		var candidates_b := [
			[Vector2(-490.0, -687.0), Vector2(310.0, -687.0)],
			[Vector2(-350.0, -560.0), Vector2(-340.0, -140.0)],
		]
		for pair in candidates_b:
			var a: Vector2 = pair[0]
			var b: Vector2 = pair[1]
			var planned := GroundRoutePlanner.plan(self,
					_special_ground_point(a.x, a.y),
					_special_ground_point(b.x, b.y), 11.0, MAP_GROUND_SAFE - 12.0)
			if planned.size() >= 2 and planned[0].distance_to(_special_convoy_start) > 25.0:
				route_b = planned
				break
	elif frontline_map == "lis_forest_freestyle":
		var lis_candidates_b := [
			[Vector2(175.0, -210.0), Vector2(185.0, 210.0)],
			[Vector2(215.0, 200.0), Vector2(205.0, -200.0)],
		]
		for pair in lis_candidates_b:
			var a: Vector2 = pair[0]
			var b: Vector2 = pair[1]
			var planned := GroundRoutePlanner.plan(self,
					_special_ground_point(a.x, a.y),
					_special_ground_point(b.x, b.y), 11.0, MAP_GROUND_SAFE - 12.0)
			if planned.size() >= 2 and planned[0].distance_to(_special_convoy_start) > 30.0:
				route_b = planned
				break
	elif frontline_map == "promzona_plavni":
		# East bridge first, then the west span on the return leg: the second
		# convoy stays dry and runs opposite the primary route.
		var promzona_raw_b: Array = [Vector2(110.0, 235.0), Vector2(110.0, 10.0),
			Vector2(110.0, -140.0), Vector2(-110.0, -140.0),
			Vector2(-110.0, 10.0), Vector2(-110.0, 205.0)]
		var promzona_raw_b_pts: Array = []
		for p2 in promzona_raw_b:
			var v2: Vector2 = p2
			promzona_raw_b_pts.append(_special_ground_point(v2.x, v2.y))
		promzona_raw_b_pts = _sanitize_ground_waypoints(promzona_raw_b_pts, false)
		var dense_b_route: Array[Vector3] = []
		for wp in promzona_raw_b_pts:
			var v: Vector3 = wp as Vector3
			dense_b_route.append(_special_ground_point(v.x, v.z))
		if dense_b_route.size() >= 2:
			var densified_b: Array[Vector3] = []
			for i in range(dense_b_route.size() - 1):
				var a: Vector3 = dense_b_route[i]
				var b: Vector3 = dense_b_route[i + 1]
				densified_b.append(a)
				var steps := maxi(1, int(ceil(a.distance_to(b) / 18.0)))
				for s in range(1, steps):
					var p := a.lerp(b, float(s) / float(steps))
					var dry := _find_dry_spot(p.x, p.z)
					densified_b.append(_special_ground_point(dry.x, dry.y))
			densified_b.append(dense_b_route[dense_b_route.size() - 1])
			route_b = densified_b
	if route_b.size() < 2:
		var base_pts: Array = [
			Vector2(-108.0, 14.0), Vector2(-52.0, 24.0),
			Vector2(12.0, 18.0), Vector2(68.0, 22.0), Vector2(118.0, 18.0),
		]
		var raw_b: Array = []
		for p2 in base_pts:
			var v2: Vector2 = p2
			var dry := _find_dry_spot(v2.x, v2.y) if not frontline_map.is_empty() else v2
			raw_b.append(_special_ground_point(dry.x, dry.y))
		if not frontline_map.is_empty():
			raw_b = _sanitize_ground_waypoints(raw_b, false)
		for wp in raw_b:
			var v: Vector3 = wp as Vector3
			route_b.append(_special_ground_point(v.x, v.z))
		if not frontline_map.is_empty() and route_b.size() >= 2:
			var dense_b: Array[Vector3] = []
			for i in range(route_b.size() - 1):
				var a: Vector3 = route_b[i]
				var b: Vector3 = route_b[i + 1]
				dense_b.append(a)
				var steps := maxi(1, int(ceil(a.distance_to(b) / 18.0)))
				for s in range(1, steps):
					var p := a.lerp(b, float(s) / float(steps))
					var dry := _find_dry_spot(p.x, p.z)
					dense_b.append(_special_ground_point(dry.x, dry.y))
			dense_b.append(route_b[route_b.size() - 1])
			route_b = dense_b
	var vehicle_b := VEHICLE.new()
	vehicle_b.kind = Vehicle.Kind.TRUCK
	vehicle_b.hostile = false
	vehicle_b.track_drone = false
	vehicle_b.move_speed = 10.5 if (frontline_map == "airport" \
			or frontline_map == "lis_forest_freestyle") else 7.8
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
	var max_leash := maxf(265.0, MAP_GROUND_SAFE * 0.85)
	var dist_a := drone.global_position.distance_to(_special_convoy.global_position)
	var dist_b := drone.global_position.distance_to(_special_convoy_b.global_position)
	var dist := minf(dist_a, dist_b)
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОН!", "STAY WITH THE CONVOYS!"))
			_play_radio_callout(_txt("ТРИМАЙТЕСЬ БЛИЖЧЕ ДО КОЛОН",
					"KEEP CLOSER TO THE CONVOYS"), true)
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
			return
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
		if _special_convoy_far_timer < 1.0:
			_special_convoy_warned = false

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
			_special_convoy_recoveries += 1
			if _special_convoy_recoveries >= 4:
				_special_convoy_recoveries = 0
				var reroute := GroundRoutePlanner.plan(self,
						_special_convoy.global_position, _special_convoy_dest,
						10.0, MAP_GROUND_SAFE - 12.0)
				if reroute.size() >= 2:
					_special_convoy.call("set_waypoints", reroute)
				else:
					_special_convoy.call("escort_emergency_advance")
			else:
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
			_special_convoy_b_recoveries += 1
			if _special_convoy_b_recoveries >= 4:
				_special_convoy_b_recoveries = 0
				var reroute_b := GroundRoutePlanner.plan(self,
						_special_convoy_b.global_position, _special_convoy_b_dest,
						10.0, MAP_GROUND_SAFE - 12.0)
				if reroute_b.size() >= 2:
					_special_convoy_b.call("set_waypoints", reroute_b)
				else:
					_special_convoy_b.call("escort_emergency_advance")
			else:
				_special_convoy_b.call("escort_emergency_advance")


func _setup_special_dawn_defense() -> void:
	_dawn_defense_pos = _special_ground_point(0.0, 52.0)
	_dawn_defense_beacon = _spawn_special_beacon(_dawn_defense_pos,
			"ОПОРНИЙ ПУНКТ", Color(0.95, 0.76, 0.28))
	var bmp_route := [
		_special_ground_point(-82.0, -38.0),
		_special_ground_point(-18.0, 36.0),
	]
	_add_vehicle(Vehicle.Kind.BMP, bmp_route, 7.2, true, true)
	var apc_route := [
		_special_ground_point(82.0, -32.0),
		_special_ground_point(20.0, 38.0),
	]
	_add_vehicle(Vehicle.Kind.APC, apc_route, 7.8, true, true, 0.0, true, "btr8")
	if Global.difficulty == Global.Difficulty.ACE:
		var tank_route := [
			_special_ground_point(0.0, -72.0),
			_special_ground_point(0.0, 22.0),
		]
		_add_vehicle(Vehicle.Kind.TANK, tank_route, 5.4, true, true)
	_spawn_special_guards([
		Vector3(-34.0, 0.0, -14.0), Vector3(36.0, 0.0, -12.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(-48.0, 0.0, -24.0), false)


func _update_dawn_defense_mission(_delta: float) -> void:
	var kill_frac := clampf(float(_mission_targets_destroyed) / float(maxi(_mission_targets_total, 1)), 0.0, 1.0)
	var time_frac := clampf(_mission_time / 90.0, 0.0, 0.25)
	var dawn_t := clampf(kill_frac * 0.75 + time_frac, 0.0, 1.0)
	if _lightning_light != null:
		_lightning_light.light_energy = lerpf(0.28, maxf(_sun_light_energy_default, 1.4), dawn_t)
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		we.environment.ambient_light_energy = lerpf(0.64, 0.78, dawn_t)
		we.environment.background_energy_multiplier = lerpf(0.28, 0.76, dawn_t)
	if _mission_targets_total > 0 and _mission_targets_destroyed >= _mission_targets_total:
		if _weather != 0:
			_weather = 0
			_apply_weather()


func _setup_special_sar_landing() -> void:
	_add_special_zone(Vector3(-65.0, 0.0, -45.0), 32.0, 2.5, "РЯТУВАЛЬНА ЗОНА · ПОСАДКА")
	_add_special_zone(Vector3(10.0, 0.0, 145.0), 38.0, 2.5, "БАЗА · ПОСАДКА")
	_special_pickup_prop = _spawn_special_pickup_marker(
			_special_zones[0]["pos"], true)
	_spawn_special_guards([
		Vector3(-32.0, 0.0, -22.0), Vector3(-84.0, 0.0, -68.0),
	], false)


func _update_sar_landing_mission(delta: float, drone: Drone) -> void:
	if _special_index >= _special_zones.size():
		_finish_special_success()
		return
	var zone: Dictionary = _special_zones[_special_index]
	var zpos: Vector3 = zone["pos"]
	var dist := drone.global_position.distance_to(zpos)
	var agl := absf(drone.global_position.y - zpos.y)
	var spd := drone.linear_velocity.length()
	if dist <= float(zone["radius"]) and agl <= 8.5 and spd <= 7.5:
		_special_hold += delta
		if _special_hold >= float(zone["hold"]):
			_complete_special_zone()
	else:
		_special_hold = maxf(_special_hold - delta * 2.0, 0.0)


func get_special_objective_info() -> Dictionary:
	if _special_extract_active:
		return {
			"pos": _special_extract_point,
			"label": _txt("ВИХІД · БАЗА", "EXFIL · BASE"),
			"progress": clampf(_special_extract_hold / 3.0, 0.0, 1.0),
			"show_progress": true,
			"color": VoltThemeScript.GOOD,
		}
	if _special_convoy != null and is_instance_valid(_special_convoy):
		var total := maxf(_special_convoy_start.distance_to(_special_convoy_dest), 1.0)
		var travelled := clampf(_special_convoy_start.distance_to(
				_special_convoy.global_position) / total, 0.0, 1.0)
		return {
			"pos": _special_convoy.global_position,
			"label": _txt("КОЛОНА", "CONVOY"),
			"progress": travelled,
			"show_progress": true,
			"color": VoltThemeScript.YELLOW,
		}
	if _special_index < _special_zones.size():
		var zone: Dictionary = _special_zones[_special_index]
		return {
			"pos": zone["pos"],
			"label": MenuUI.translate_text(str(zone["label"])),
			"progress": clampf(_special_hold / maxf(float(zone["hold"]), 0.01), 0.0, 1.0),
			"show_progress": true,
			"color": VoltThemeScript.YELLOW,
		}
	return {}


## Promzona/Plavni campaign layout.  Recon lives on the dry dikes, armour
## crosses only on the two authored bridge decks, and the air sorties sweep
## the full 768 m sector instead of the legacy compact arena.
func _spawn_promzona_combat_mission(mission_id: int) -> void:
	match mission_id:
		1:
			# Spread infantry across 4 distant sectors of the 3x Promzona/Plavni map (2304x2304 m).
			var spots := [
				[Vector3(-520.0, 0.0, 360.0), Vector3(0.0, 0.0, 1.0), 26.0],
				[Vector3(440.0, 0.0, 460.0), Vector3(1.0, 0.0, 0.0), 24.0],
				[Vector3(560.0, 0.0, -340.0), Vector3(0.0, 0.0, -1.0), 26.0],
				[Vector3(-420.0, 0.0, -440.0), Vector3(1.0, 0.0, 0.0), 24.0],
			]
			var per_spot := 2
			if Global.difficulty == Global.Difficulty.RECRUIT:
				per_spot = 1
			for spot in spots:
				var base: Vector3 = spot[0]
				var axis: Vector3 = spot[1]
				var patrol_dist := float(spot[2])
				for k in range(per_spot):
					var lateral := (float(k) - float(per_spot - 1) * 0.5) * 42.0
					var p := base + Vector3(axis.z, 0.0, -axis.x) * lateral
					var dry := _find_dry_spot(p.x, p.z)
					var safe := _ensure_enemy_xz_clearance(
							dry, 105.0, MAP_GROUND_SAFE - 18.0, false)
					var variant := "spetsnaz" if (Global.difficulty == Global.Difficulty.ACE and k == 1) else ""
					_add_mission_infantry(Vector3(safe.x, 0.0, safe.y), axis,
							patrol_dist, 1.55, true, variant)
		2:
			# Distinct far-apart patrol corridors across the 3x Promzona/Plavni map.
			var west_col := [
				Vector3(-560.0, 0.0, 420.0), Vector3(-520.0, 0.0, 40.0),
				Vector3(-480.0, 0.0, -460.0),
			]
			var east_col := [
				Vector3(540.0, 0.0, 440.0), Vector3(520.0, 0.0, 20.0),
				Vector3(480.0, 0.0, -440.0),
			]
			_add_vehicle(Vehicle.Kind.TANK, west_col, randf_range(5.2, 6.2), true, true)
			_add_vehicle(Vehicle.Kind.APC, east_col, randf_range(9.8, 11.2), true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_vehicle(Vehicle.Kind.BMP, [
					Vector3(-220.0, 0.0, 560.0), Vector3(260.0, 0.0, 540.0),
					Vector3(340.0, 0.0, 240.0),
				], 8.6, true, true)
			_add_vehicle(Vehicle.Kind.TRUCK, [
				Vector3(-460.0, 0.0, -600.0), Vector3(380.0, 0.0, -580.0),
			], 6.4, true, false, 0.0, true, "mlrs")
			_add_mission_infantry(Vector3(-490.0, 0.0, 390.0), Vector3(0.0, 0.0, 1.0), 22.0, 1.7, false)
			_add_mission_infantry(Vector3(460.0, 0.0, -390.0), Vector3(0.0, 0.0, -1.0), 22.0, 1.7, false)
			_add_aa_gun(Vector3(-580.0, 0.0, -360.0), false)
			_add_aa_gun(Vector3(560.0, 0.0, 340.0), false)
		3:
			var heli_pts := []
			for i in range(10):
				var t := TAU * float(i) / 10.0
				heli_pts.append(Vector3(cos(t) * 200.0, 0.0, -90.0 + sin(t) * 170.0))
			var heli_alt := randf_range(32.0, 48.0)
			_add_vehicle(Vehicle.Kind.HELI, heli_pts, randf_range(10.5, 12.5),
					true, true, heli_alt)
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(-480.0, 0.0, -560.0), Vector3(440.0, 0.0, -560.0),
				Vector3(440.0, 0.0, -280.0), Vector3(-480.0, 0.0, -280.0),
			], 4.2, true, true)
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(460.0, 0.0, -220.0), Vector3(460.0, 0.0, 420.0),
			], 4.4, true, true, 0.0, true, "spaag")
			if Global.difficulty == Global.Difficulty.ACE:
				_add_vehicle(Vehicle.Kind.BMP, [
					Vector3(-510.0, 0.0, 410.0), Vector3(-510.0, 0.0, -240.0),
				], 8.4, true, true)
			_add_mission_infantry(Vector3(420.0, 0.0, 460.0), Vector3(1.0, 0.0, 0.0), 22.0, 1.7, false)
			_add_aa_gun(Vector3(-460.0, 0.0, 420.0), false)
			_add_aa_gun(Vector3(480.0, 0.0, -420.0), false)
		4:
			var p_pts1 := [
				Vector3(-220.0, 0.0, 60.0), Vector3(-220.0, 0.0, -240.0),
				Vector3(220.0, 0.0, -240.0), Vector3(220.0, 0.0, 60.0),
			]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts1,
					randf_range(AIR_MISSION_SHAHED_SPEED.x, AIR_MISSION_SHAHED_SPEED.y),
					true, false, randf_range(34.0, 42.0))
			var p_pts2 := [
				Vector3(180.0, 0.0, 40.0), Vector3(-180.0, 0.0, 40.0),
				Vector3(-180.0, 0.0, -200.0), Vector3(180.0, 0.0, -200.0),
			]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts2,
					randf_range(AIR_MISSION_SHAHED_SPEED.x, AIR_MISSION_SHAHED_SPEED.y),
					true, false, randf_range(42.0, 52.0))
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(-140.0, 0.0, -230.0), Vector3(-60.0, 0.0, -230.0),
				Vector3(-60.0, 0.0, -120.0), Vector3(-140.0, 0.0, -120.0),
			], 4.5, true, true)
			_add_vehicle(Vehicle.Kind.SHAHED, [
				Vector3(-160.0, 0.0, -160.0), Vector3(160.0, 0.0, -160.0),
			], Vehicle.RECON_ORBIT_SPEED, true, false, randf_range(65.0, 95.0), true, "recon_uav")
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_vehicle(Vehicle.Kind.BMP, [
					Vector3(-110.0, 0.0, 180.0), Vector3(-110.0, 0.0, -120.0),
				], 9.2, true, true)
			if Global.difficulty == Global.Difficulty.ACE:
				_add_vehicle(Vehicle.Kind.APC, [
					Vector3(110.0, 0.0, -140.0), Vector3(110.0, 0.0, 190.0),
				], 9.6, true, true, 0.0, true, "btr8")
			_add_aa_gun(Vector3(42.0, 0.0, 165.0), false)
			_add_aa_gun(Vector3(110.0, 0.0, 155.0), false)


## Structured 4-Stage Escalating Combat Missions (20-minute time limit per mission):
##   Mission 1: Find & destroy the enemy Infantry squad (6 patrolling soldiers).
##   Mission 2: Find & destroy the T-72 Tank and BTR-90 APC (guarded by infantry).
##   Mission 3: Find & destroy the attack Helicopter (covered by mobile SAM).
##   Mission 4: Intercept & destroy high-speed Shahed-136 loitering munitions + escort.

## Spawns mission-specific reinforcement squads & armor for extended campaign
## missions (TAC-05..TAC-20) on any combat map (BigLevel, Airport, Ruins, Lis).
func _spawn_extended_mission_reinforcements(mission_id: int) -> void:
	var row := MissionCatalog.get_campaign_entry(mission_id)
	var extra_inf := int(row.get("extra_inf", 0))
	var extra_veh := int(row.get("extra_veh", 0))
	if extra_inf <= 0 and extra_veh <= 0:
		return
	var variants := ["assault", "heavy", "sniper", "spetsnaz"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ext_mission_%d_%s" % [mission_id, frontline_map])
	var max_r := clampf(MAP_GROUND_SAFE - 65.0, 120.0, 320.0)
	var min_r := minf(160.0, max_r * 0.65)
	for i in range(extra_inf):
		var ang := (float(i) / maxf(float(extra_inf), 1.0)) * TAU + rng.randf_range(-0.35, 0.35)
		var dist := rng.randf_range(min_r, max_r)
		var p := _special_ground_point(cos(ang) * dist, sin(ang) * dist)
		var ivar: String = variants[(mission_id + i) % variants.size()]
		var pang := rng.randf() * TAU
		_add_mission_infantry(p, Vector3(cos(pang), 0.0, sin(pang)), rng.randf_range(14.0, 24.0), rng.randf_range(1.0, 1.3), true, ivar)
	var v_max_r := clampf(MAP_GROUND_SAFE - 85.0, 120.0, 320.0)
	var v_min_r := minf(180.0, v_max_r * 0.65)
	for v_i in range(extra_veh):
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(v_min_r, v_max_r)
		var raw_x := cos(ang) * dist
		var raw_z := sin(ang) * dist
		if frontline_map == "lis_forest_freestyle" and absf(raw_x) < 140.0:
			raw_x = 165.0 if (v_i % 2 == 0) else -175.0
		var c := _open_vehicle_start(_special_ground_point(raw_x, raw_z), true)
		var side: Vector3
		var ortho: Vector3
		if frontline_map == "lis_forest_freestyle":
			# Keep patrol loop along a single dry river bank so vehicles never ping-pong across the stream.
			var bank_sign := 1.0 if c.x >= 0.0 else -1.0
			side = Vector3(0.0, 0.0, 52.0)
			ortho = Vector3(bank_sign * 34.0, 0.0, 0.0)
		else:
			side = Vector3(-sin(ang), 0.0, cos(ang)) * 48.0
			ortho = Vector3(cos(ang), 0.0, sin(ang)) * 38.0
		var box := [c - side, c + side, c + side + ortho, c - side + ortho]
		var kind := Vehicle.Kind.TANK if (mission_id >= 11 and v_i == 0) else Vehicle.Kind.APC
		_add_vehicle(kind, box, rng.randf_range(4.8, 6.2), true, true)


func _spawn_combat_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	randomize()
	# Dynamic operational deployment zones per sortie (_mission_offset is added directly below).
	_offset_targets = false
	_mission_offset = Vector3(randf_range(-28.0, 28.0), 0.0, randf_range(-22.0, 22.0))

	if frontline_map == "promzona_plavni":
		_spawn_promzona_combat_mission(MissionCatalog.get_campaign_archetype(mission_id))
		_spawn_extended_mission_reinforcements(mission_id)
		if mission_id != 1:
			_spawn_frontline_bonus_targets()
		print("[BigLevel] spawned Promzona/Plavni Combat Mission %d/20 with %d required targets" % [
			mission_id, _mission_targets_total
		])
		return

	match MissionCatalog.get_campaign_archetype(mission_id):
		1:
			# МІСІЯ 1: Знайти і знищити піхоту (Легка складність)
			var sector_roll := randi() % 3
			var base_center := Vector3(0.0, 0.0, 75.0) + _mission_offset
			if frontline_map == "lis_forest_freestyle":
				var lis_centers := [
					Vector3(-175.0, 0.0, 45.0),
					Vector3(165.0, 0.0, -35.0),
					Vector3(135.0, 0.0, 125.0),
				]
				base_center = (lis_centers[sector_roll] as Vector3) + _mission_offset
				var dry_bc := _find_dry_spot(base_center.x, base_center.z)
				base_center.x = dry_bc.x
				base_center.z = dry_bc.y
			elif sector_roll == 1:
				base_center = Vector3(-65.0, 0.0, 55.0) + _mission_offset
			elif sector_roll == 2:
				base_center = Vector3(65.0, 0.0, 65.0) + _mission_offset
			var sp_xz := _player_spawn_xz()
			if Vector2(base_center.x, base_center.z).distance_to(sp_xz) < 125.0:
				var safe_bc := _ensure_enemy_xz_clearance(
						Vector2(base_center.x, base_center.z), 125.0, MAP_GROUND_SAFE - 24.0, false)
				base_center.x = safe_bc.x
				base_center.z = safe_bc.y

			var inf_count := 6
			if Global.difficulty == Global.Difficulty.RECRUIT:
				inf_count = 4
			elif Global.difficulty == Global.Difficulty.ACE:
				inf_count = 8
			var squad_offsets := [
				Vector3(-58.0, 0.0, -18.0),
				Vector3(56.0, 0.0, 12.0),
				Vector3(4.0, 0.0, 62.0),
			]
			for i in range(inf_count):
				var squad_idx := i % squad_offsets.size()
				var member_idx := i / squad_offsets.size()
				var squad_center: Vector3 = base_center + (squad_offsets[squad_idx] as Vector3)
				var angle := float(member_idx) * 2.1 + float(squad_idx) * 0.9 + randf_range(-0.25, 0.25)
				var dist := randf_range(15.0, 26.0)
				var pos := squad_center + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
				# Patrol tangentially around squad center so soldiers never converge into one pile.
				var axis := Vector3(-sin(angle), 0.0, cos(angle)).normalized()
				var p_dist := randf_range(9.0, 15.0)
				var p_spd := randf_range(1.05, 1.35)
				var inf_var: String = ["assault", "heavy", "sniper"][i % 3]
				if Global.difficulty == Global.Difficulty.ACE and i >= 6:
					inf_var = "spetsnaz"  # ACE elites map to the sniper rig
				_add_mission_infantry(pos, axis, p_dist, p_spd, true, inf_var)

		2:
			# МІСІЯ 2: Знайти і знищити Танк і БТР (Середня складність)
			var tank_rot := randf_range(-0.35, 0.35)
			var apc_rot := randf_range(-0.35, 0.35)
			# Distinct non-overlapping flank corridors (west = tank, east = APC)
			var tank_box := [
				Vector3(-128.0, 0.0, 46.0).rotated(Vector3.UP, tank_rot * 0.4) + _mission_offset,
				Vector3(-56.0, 0.0, 46.0).rotated(Vector3.UP, tank_rot * 0.4) + _mission_offset,
				Vector3(-56.0, 0.0, -28.0).rotated(Vector3.UP, tank_rot * 0.4) + _mission_offset,
				Vector3(-128.0, 0.0, -28.0).rotated(Vector3.UP, tank_rot * 0.4) + _mission_offset,
			]
			var apc_box := [
				Vector3(132.0, 0.0, 82.0).rotated(Vector3.UP, apc_rot * 0.4) + _mission_offset,
				Vector3(56.0, 0.0, 82.0).rotated(Vector3.UP, apc_rot * 0.4) + _mission_offset,
				Vector3(56.0, 0.0, 6.0).rotated(Vector3.UP, apc_rot * 0.4) + _mission_offset,
				Vector3(132.0, 0.0, 6.0).rotated(Vector3.UP, apc_rot * 0.4) + _mission_offset,
			]
			if frontline_map == "lis_forest_freestyle":
				# Розводимо колони на сухі західний і східний гребені долини Лісу.
				tank_box = [
					Vector3(-210.0, 0.0, -70.0) + _mission_offset,
					Vector3(-125.0, 0.0, -70.0) + _mission_offset,
					Vector3(-125.0, 0.0, 95.0) + _mission_offset,
					Vector3(-210.0, 0.0, 95.0) + _mission_offset,
				]
				apc_box = [
					Vector3(120.0, 0.0, -85.0) + _mission_offset,
					Vector3(205.0, 0.0, -85.0) + _mission_offset,
					Vector3(205.0, 0.0, 105.0) + _mission_offset,
					Vector3(120.0, 0.0, 105.0) + _mission_offset,
				]
			_add_vehicle(Vehicle.Kind.TANK, tank_box, randf_range(5.2, 6.2), true, true)
			_add_vehicle(Vehicle.Kind.APC, apc_box, randf_range(9.8, 11.2), true, true)

			if Global.difficulty == Global.Difficulty.ACE:
				var bmp_box := [
					Vector3(-56.0, 0.0, 18.0) + _mission_offset,
					Vector3(56.0, 0.0, 18.0) + _mission_offset,
				]
				if frontline_map == "lis_forest_freestyle":
					bmp_box = [
						Vector3(140.0, 0.0, -145.0) + _mission_offset,
						Vector3(220.0, 0.0, -45.0) + _mission_offset,
					]
				_add_vehicle(Vehicle.Kind.BMP, bmp_box, 8.6, true, true)

			if Global.difficulty != Global.Difficulty.RECRUIT:
				var mlrs_box := [
					Vector3(-48.0, 0.0, 138.0) + _mission_offset,
					Vector3(48.0, 0.0, 138.0) + _mission_offset,
				]
				if frontline_map == "lis_forest_freestyle":
					mlrs_box = [
						Vector3(-190.0, 0.0, 130.0) + _mission_offset,
						Vector3(-130.0, 0.0, 190.0) + _mission_offset,
					]
				_add_vehicle(Vehicle.Kind.TRUCK, mlrs_box, 6.4, true, false, 0.0, true, "mlrs")

			var p1_pos := Vector3(randf_range(-115.0, -82.0), 0.0, randf_range(88.0, 118.0)) + _mission_offset
			var p2_pos := Vector3(randf_range(82.0, 118.0), 0.0, randf_range(-42.0, -16.0)) + _mission_offset
			if frontline_map == "lis_forest_freestyle":
				p1_pos = Vector3(-165.0, 0.0, 15.0) + _mission_offset
				p2_pos = Vector3(165.0, 0.0, 20.0) + _mission_offset
			_add_mission_infantry(p1_pos, Vector3(1.0, 0.0, 0.0), 14.0, 1.7, false)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_mission_infantry(p2_pos, Vector3(-1.0, 0.0, 0.0), 14.0, 1.7, false)
			_add_aa_gun(Vector3(-135.0, 0.0, -55.0) if frontline_map == "lis_forest_freestyle" \
					else Vector3(0.0, 0.0, 32.0), false)

		3:
			# МІСІЯ 3: Гелікоптер (Важка складність — повітряна ціль + мобільна ППО)
			var h_center_x := randf_range(-25.0, 25.0) + _mission_offset.x
			var h_center_z := randf_range(15.0, 42.0) + _mission_offset.z
			var h_radius := randf_range(65.0, 88.0)
			var h_height := randf_range(AIR_MISSION_HELI_ALT.x, AIR_MISSION_HELI_ALT.y)
			var h_speed := randf_range(AIR_MISSION_HELI_SPEED.x, AIR_MISSION_HELI_SPEED.y)
			if frontline_map == "lis_forest_freestyle":
				# На лісистій гористій карті Мі-24/Ка-52 тримає курс над кронами та яром.
				h_center_x = randf_range(-30.0, 30.0)
				h_center_z = randf_range(-20.0, 35.0)
				h_radius = randf_range(95.0, 130.0)
				h_height = randf_range(38.0, 54.0)
				h_speed *= 1.06
			var heli_pts := _loop_waypoints(h_center_x, h_center_z, h_radius, 8, 0.2)
			_add_vehicle(Vehicle.Kind.HELI, heli_pts, h_speed, true, true, h_height)

			var sam_rot := randf_range(-0.4, 0.4)
			var sam_box := [
				Vector3(-55.0, 0.0, 48.0).rotated(Vector3.UP, sam_rot) + _mission_offset,
				Vector3(55.0, 0.0, 48.0).rotated(Vector3.UP, sam_rot) + _mission_offset,
				Vector3(55.0, 0.0, -22.0).rotated(Vector3.UP, sam_rot) + _mission_offset,
				Vector3(-55.0, 0.0, -22.0).rotated(Vector3.UP, sam_rot) + _mission_offset,
			]
			if frontline_map == "lis_forest_freestyle":
				sam_box = [
					Vector3(135.0, 0.0, -45.0) + _mission_offset,
					Vector3(210.0, 0.0, -45.0) + _mission_offset,
					Vector3(210.0, 0.0, 75.0) + _mission_offset,
					Vector3(135.0, 0.0, 75.0) + _mission_offset,
				]
			_add_vehicle(Vehicle.Kind.SAM, sam_box, 4.2, true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				var spaag_box := [
					Vector3(-85.0, 0.0, 105.0) + _mission_offset,
					Vector3(-20.0, 0.0, 128.0) + _mission_offset,
				]
				if frontline_map == "lis_forest_freestyle":
					spaag_box = [
						Vector3(-215.0, 0.0, 60.0) + _mission_offset,
						Vector3(-150.0, 0.0, 150.0) + _mission_offset,
					]
				_add_vehicle(Vehicle.Kind.SAM, spaag_box, 4.4, true, true, 0.0, true, "spaag")
			if Global.difficulty == Global.Difficulty.ACE:
				var m3_bmp := [
					Vector3(-200.0, 0.0, -40.0) + _mission_offset,
					Vector3(-120.0, 0.0, 60.0) + _mission_offset,
				] if frontline_map == "lis_forest_freestyle" else [
					Vector3(-62.0, 0.0, 14.0) + _mission_offset,
					Vector3(62.0, 0.0, 14.0) + _mission_offset,
				]
				_add_vehicle(Vehicle.Kind.BMP, m3_bmp, 8.4, true, true)
			_add_aa_gun(Vector3(-175.0, 0.0, 45.0) if frontline_map == "lis_forest_freestyle" \
					else Vector3(-56.0, 0.0, 42.0), false)
			_add_aa_gun(Vector3(165.0, 0.0, -75.0) if frontline_map == "lis_forest_freestyle" \
					else Vector3(56.0, 0.0, 12.0), false)

		4:
			# МІСІЯ 4: Шахед (Максимальна складність — швидкісні повітряні цілі + ЗРК та БМП прикриття)
			# On the 900 m airport the authored 230 m loop sits in one corner
			# and flies through hangars.  Scale the patrol box and climb above
			# the ruins so the targets are reachable and predictable.
			var air_scale := 1.0
			if frontline_map == "airport":
				air_scale = clampf(MAP_AIR_SAFE / 168.0, 1.0, 2.6)
			elif frontline_map == "lis_forest_freestyle":
				air_scale = clampf(MAP_AIR_SAFE / 180.0, 1.0, 2.2)
			var sh1_alt := randf_range(AIR_MISSION_SHAHED_ALT_1.x,
					AIR_MISSION_SHAHED_ALT_1.y)
			var sh2_alt := randf_range(AIR_MISSION_SHAHED_ALT_2.x,
					AIR_MISSION_SHAHED_ALT_2.y)
			var sh_speed_mul := 1.0
			if frontline_map == "airport":
				sh1_alt = clampf(maxf(sh1_alt * air_scale, 62.0), 20.0, 105.0)
				sh2_alt = clampf(maxf(sh2_alt * air_scale, 62.0), 20.0, 105.0)
			elif frontline_map == "lis_forest_freestyle":
				sh1_alt = randf_range(44.0, 58.0)
				sh2_alt = randf_range(52.0, 68.0)
				sh_speed_mul = 1.08
			var ang := randf_range(-0.25, 0.25)
			var p_pts1 := [
				Vector3(-115.0, 0.0, 62.0).rotated(Vector3.UP, ang) + _mission_offset,
				Vector3(115.0, 0.0, 62.0).rotated(Vector3.UP, ang) + _mission_offset,
				Vector3(115.0, 0.0, -26.0).rotated(Vector3.UP, ang) + _mission_offset,
				Vector3(-115.0, 0.0, -26.0).rotated(Vector3.UP, ang) + _mission_offset,
			]
			if frontline_map == "airport":
				for i in range(p_pts1.size()):
					p_pts1[i] = Vector3(p_pts1[i].x * air_scale, 0.0,
							p_pts1[i].z * air_scale)
			elif frontline_map == "lis_forest_freestyle":
				p_pts1 = [
					Vector3(-230.0, 0.0, -180.0),
					Vector3(210.0, 0.0, -110.0),
					Vector3(190.0, 0.0, 170.0),
					Vector3(-210.0, 0.0, 95.0),
				]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts1,
					randf_range(AIR_MISSION_SHAHED_SPEED.x,
							AIR_MISSION_SHAHED_SPEED.y) * sh_speed_mul,
					true, false, sh1_alt)

			var p_pts2 := [
				Vector3(120.0, 0.0, 24.0).rotated(Vector3.UP, -ang) + _mission_offset,
				Vector3(-120.0, 0.0, 24.0).rotated(Vector3.UP, -ang) + _mission_offset,
				Vector3(-120.0, 0.0, 82.0).rotated(Vector3.UP, -ang) + _mission_offset,
				Vector3(120.0, 0.0, 82.0).rotated(Vector3.UP, -ang) + _mission_offset,
			]
			if frontline_map == "airport":
				for i in range(p_pts2.size()):
					p_pts2[i] = Vector3(p_pts2[i].x * air_scale, 0.0,
							p_pts2[i].z * air_scale)
			elif frontline_map == "lis_forest_freestyle":
				p_pts2 = [
					Vector3(220.0, 0.0, -170.0),
					Vector3(-195.0, 0.0, -135.0),
					Vector3(-225.0, 0.0, 185.0),
					Vector3(205.0, 0.0, 120.0),
				]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts2,
					randf_range(AIR_MISSION_SHAHED_SPEED.x,
							AIR_MISSION_SHAHED_SPEED.y) * sh_speed_mul,
					true, false, sh2_alt)

			if Global.difficulty != Global.Difficulty.RECRUIT:
				var recon_pts := [
					Vector3(-170.0, 0.0, 120.0) + _mission_offset,
					Vector3(-130.0, 0.0, 150.0) + _mission_offset,
				]
				if frontline_map == "lis_forest_freestyle":
					recon_pts = [Vector3(-220.0, 0.0, 130.0), Vector3(-190.0, 0.0, 160.0)]
				elif frontline_map == "airport":
					recon_pts = [
						Vector3(-170.0 * air_scale, 0.0, 120.0 * air_scale),
						Vector3(-130.0 * air_scale, 0.0, 150.0 * air_scale),
					]
				_add_vehicle(Vehicle.Kind.SHAHED, recon_pts, Vehicle.RECON_ORBIT_SPEED,
						true, false, randf_range(65.0, 95.0), true, "recon_uav")

			var m4_sam := [
				Vector3(-210.0, 0.0, -80.0) + _mission_offset,
				Vector3(-130.0, 0.0, 70.0) + _mission_offset,
			] if frontline_map == "lis_forest_freestyle" else [
				Vector3(randf_range(-72.0, -50.0), 0.0, randf_range(40.0, 65.0)) + _mission_offset,
				Vector3(randf_range(50.0, 72.0), 0.0, randf_range(40.0, 65.0)) + _mission_offset,
			]
			_add_vehicle(Vehicle.Kind.SAM, m4_sam, 4.5, true, true)

			if Global.difficulty != Global.Difficulty.RECRUIT:
				var m4_bmp := [
					Vector3(145.0, 0.0, -90.0) + _mission_offset,
					Vector3(215.0, 0.0, 70.0) + _mission_offset,
				] if frontline_map == "lis_forest_freestyle" else [
					Vector3(randf_range(58.0, 82.0), 0.0, randf_range(12.0, 32.0)) + _mission_offset,
					Vector3(randf_range(-82.0, -58.0), 0.0, randf_range(12.0, 32.0)) + _mission_offset,
				]
				_add_vehicle(Vehicle.Kind.BMP, m4_bmp, 9.2, true, true)
			if Global.difficulty == Global.Difficulty.ACE:
				var m4_apc := [
					Vector3(-185.0, 0.0, 120.0) + _mission_offset,
					Vector3(-115.0, 0.0, 190.0) + _mission_offset,
				] if frontline_map == "lis_forest_freestyle" else [
					Vector3(-68.0, 0.0, -18.0) + _mission_offset,
					Vector3(68.0, 0.0, -18.0) + _mission_offset,
				]
				_add_vehicle(Vehicle.Kind.APC, m4_apc, 9.6, true, true, 0.0, true, "btr8")
			_add_aa_gun(Vector3(-180.0, 0.0, 25.0) if frontline_map == "lis_forest_freestyle" \
					else Vector3(-68.0, 0.0, 26.0), false)
			_add_aa_gun(Vector3(185.0, 0.0, 50.0) if frontline_map == "lis_forest_freestyle" \
					else Vector3(68.0, 0.0, 48.0), false)

	_offset_targets = false
	if frontline_map != "" and mission_id != 1:
		_spawn_frontline_bonus_targets()

	print("[BigLevel] spawned Combat Mission %d/20 with %d required targets" % [
		mission_id, _mission_targets_total
	])


## Dynamic pressure: every ~24 s a small enemy patrol arrives near the
## objective area.  They are bonus targets (not required for completion), so
## the mission logic stays intact while the battlefield does not feel static.
var _reinforcement_wave := 0


func _start_reinforcements() -> void:
	if Global.play_mode != Global.PlayMode.COMBAT or Global.special_mission > 0 \
			or Global.combat_mission == 1:
		return
	var timer := Timer.new()
	timer.name = "ReinforcementTimer"
	timer.wait_time = 24.0
	timer.autostart = true
	timer.timeout.connect(_spawn_reinforcement_wave)
	add_child(timer)


func _spawn_reinforcement_wave() -> void:
	if _mission_finished or _reinforcement_wave >= 4:
		return
	_reinforcement_wave += 1
	if _reinforcement_wave >= 4:
		var timer := get_node_or_null("ReinforcementTimer") as Timer
		if timer != null:
			timer.stop()
	var center := Vector3(_mission_offset.x, 0.0, 100.0 + _mission_offset.z)
	var angle := randf() * TAU
	var dist := randf_range(45.0, 85.0)
	var pos := center + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	var axis := Vector3(cos(angle + 1.2), 0.0, sin(angle + 1.2))
	var classes := ["assault", "heavy", "sniper", "spetsnaz"]
	var v1: String = classes[_reinforcement_wave % classes.size()]
	var v2: String = classes[(_reinforcement_wave + 1) % classes.size()]
	_add_mission_infantry(pos, axis, 12.0, 1.8, false, v1)
	_add_mission_infantry(pos + Vector3(6.0, 0.0, -5.0), axis, 12.0, 1.9, false, v2)
	ExplosionScript.smoke_column(self, Vector3(pos.x, _find_ground_y(pos.x, pos.z) + 0.5, pos.z), 12.0)
	_set_flash("ПІДКРІПЛЕННЯ ПРОТИВНИКА · ПІХОТА" if not MenuUI.is_english()
			else "ENEMY REINFORCEMENTS · INFANTRY")


## Optional infantry squads guarding the authored Blender landmarks.  They are
## not required for mission completion, but award score and make the hospital,
## checkpoint, factory and bridge approaches feel defended.
func _spawn_frontline_bonus_targets() -> void:
	var spots: Array = []
	match frontline_map:
		"promzona_plavni":
			spots = [
				[Vector3(-540.0, 0.0, 460.0), Vector3(0.0, 0.0, 1.0), 22.0],
				[Vector3(520.0, 0.0, -420.0), Vector3(0.0, 0.0, -1.0), 22.0],
				[Vector3(240.0, 0.0, 520.0), Vector3(1.0, 0.0, 0.0), 24.0],
			]
		"village":
			spots = [
				[Vector3(-135.0, 0.0, 85.0), Vector3(1.0, 0.0, 0.0), 14.0],
				[Vector3(28.0, 0.0, 138.0), Vector3(0.0, 0.0, -1.0), 12.0],
				[Vector3(-105.0, 0.0, 48.0), Vector3(0.6, 0.0, 1.0), 16.0],
			]
		"industrial":
			spots = [
				[Vector3(128.0, 0.0, 84.0), Vector3(1.0, 0.0, 0.0), 15.0],
				[Vector3(-64.0, 0.0, -34.0), Vector3(1.0, 0.0, 0.2), 14.0],
				[Vector3(-96.0, 0.0, 26.0), Vector3(0.4, 0.0, -1.0), 13.0],
			]
		"wetlands":
			spots = [
				[Vector3(135.0, 0.0, 110.0), Vector3(-1.0, 0.0, 0.0), 14.0],
				[Vector3(-36.0, 0.0, -72.0), Vector3(0.0, 0.0, 1.0), 16.0],
				[Vector3(96.0, 0.0, -72.0), Vector3(1.0, 0.0, 0.0), 15.0],
			]
		_:
			spots = [
				[Vector3(-140.0, 0.0, -58.0), Vector3(1.0, 0.0, 0.0), 14.0],
				[Vector3(40.0, 0.0, -68.0), Vector3(0.0, 0.0, 1.0), 15.0],
				[Vector3(-110.0, 0.0, 96.0), Vector3(-1.0, 0.0, 0.0), 13.0],
			]
	for spot in spots:
		var p: Vector3 = spot[0]
		var axis: Vector3 = spot[1]
		_add_mission_infantry(p, axis, float(spot[2]), 1.68, false)


func _make_multimesh(mesh: Mesh, material: Material,
		transforms: Array[Transform3D], colors: Array[Color] = [],
		shadows: bool = false) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	# MultiMesh only lets use_colors change while the instance count is zero.
	multi.use_colors = not colors.is_empty()
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i, transforms[i])
		if multi.use_colors and i < colors.size():
			multi.set_instance_color(i, colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = float(QualityManagerScript.get_value("veg_range", 1100.0))
	instance.visibility_range_end_margin = 160.0
	return instance


func _spawn_vegetation(density: int, min_radius: float, max_radius: float,
		conifer_ratio: float) -> void:
	# The old procedural birch/spruce lollipops (cylinder trunk + displaced
	# ellipsoid canopy) are retired.  All trees now come from the Blender
	# vegetation library through frontline_terrain._build_treelines().
	return
	@warning_ignore("unreachable_code")
	var veg_mult := float(QualityManagerScript.get_value("veg_density", 0.85))
	density = maxi(160, int(round(float(density) * veg_mult)))
	# Pine / Spruce trunk
	var pine_trunk_mesh := CylinderMesh.new()
	pine_trunk_mesh.top_radius = 0.11
	pine_trunk_mesh.bottom_radius = 0.22
	pine_trunk_mesh.height = 4.2
	pine_trunk_mesh.radial_segments = 6
	pine_trunk_mesh.rings = 1

	# Silver Birch slender white trunk
	var birch_trunk_mesh := CylinderMesh.new()
	birch_trunk_mesh.top_radius = 0.09
	birch_trunk_mesh.bottom_radius = 0.21
	birch_trunk_mesh.height = 6.2
	birch_trunk_mesh.radial_segments = 7
	birch_trunk_mesh.rings = 1

	# Layered conifer needle tiers: narrower and rounder than the old wide
	# cylinders, with enough radial segments that a nearby tree does not show
	# giant flat facets, animated by the shared foliage wind shader.
	var cone_low := FoliageSystemScript.make_cone_mesh(2.00, 3.8, 12, 0.13)
	var cone_mid := FoliageSystemScript.make_cone_mesh(1.55, 3.3, 12, 0.13)
	var cone_top := FoliageSystemScript.make_cone_mesh(1.00, 2.8, 10, 0.13)

	# Birch & deciduous multi-clustered leafy canopies.  The noise-displaced
	# ellipsoids break the perfectly round "lollipop" outline, which is what
	# separated the old trees from the reference.
	var leaf_main := FoliageSystemScript.make_canopy_mesh(7, 4, 0.18, 1.65, 3.9)
	var leaf_side := FoliageSystemScript.make_canopy_mesh(6, 3, 0.18, 1.15, 2.5)

	# Low bushes / undergrowth
	var bush_mesh := FoliageSystemScript.make_canopy_mesh(6, 3, 0.22, 0.85, 1.5)

	var pine_trunk_mat := _veg_material(Color(0.24, 0.16, 0.10), 0.96, false)
	var birch_trunk_mat := _veg_material(Color(0.78, 0.76, 0.72), 0.92, false)
	var conifer_mat := FoliageSystemScript.make_wind_material(Color(0.94, 1.0, 0.90))
	var leaf_mat := FoliageSystemScript.make_wind_material(Color(1.0, 1.0, 1.0))
	var bush_mat := FoliageSystemScript.make_wind_material(Color(0.96, 1.0, 0.92))

	var pine_trunk_xf: Array[Transform3D] = []
	var pine_trunk_col: Array[Color] = []
	var birch_trunk_xf: Array[Transform3D] = []
	var birch_trunk_col: Array[Color] = []
	var cone_low_xf: Array[Transform3D] = []
	var cone_mid_xf: Array[Transform3D] = []
	var cone_top_xf: Array[Transform3D] = []
	var leaf_main_xf: Array[Transform3D] = []
	var leaf_side_xf: Array[Transform3D] = []
	var bush_xf: Array[Transform3D] = []
	var cone_low_col: Array[Color] = []
	var cone_mid_col: Array[Color] = []
	var cone_top_col: Array[Color] = []
	var leaf_main_col: Array[Color] = []
	var leaf_side_col: Array[Color] = []
	var bush_col: Array[Color] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026 + density

	# Palette of physically calibrated linear-friendly birch & deciduous foliage tones
	# matching the reference visual (deep forest green, birch green, sunlit lime, golden birch, russet autumn):
	var foliage_palette := [
		Color(0.24, 0.40, 0.14), # deep birch green
		Color(0.30, 0.48, 0.17), # natural summer green
		Color(0.40, 0.56, 0.21), # sunlit lime-green
		Color(0.56, 0.50, 0.20), # golden yellow birch
		Color(0.50, 0.31, 0.14), # autumn amber-russet
	]

	# 1. Curated hero silver birches around the Industrial Complex and Train
	var fac_z := -28.0 if Global.play_mode == Global.PlayMode.TRAINING else (-60.0 if Global.play_mode == Global.PlayMode.COMBAT else 0.0)
	var hero_spots := [
		Vector3(-44.0, 0.0, fac_z + 18.0),
		Vector3(-38.0, 0.0, fac_z + 21.0),
		Vector3(-21.0, 0.0, fac_z + 15.0),
		Vector3(-15.0, 0.0, fac_z + 18.0),
		Vector3(-7.0, 0.0, fac_z + 19.0),
		Vector3(-2.5, 0.0, fac_z + 15.0),
		Vector3(3.0, 0.0, fac_z + 17.0),
		Vector3(9.5, 0.0, fac_z + 19.0),
		Vector3(62.0, 0.0, fac_z - 12.0),
		Vector3(68.0, 0.0, fac_z - 6.0),
		Vector3(-62.0, 0.0, fac_z - 8.0),
		Vector3(-56.0, 0.0, fac_z + 8.0),
	]
	for idx in range(hero_spots.size()):
		var hp: Vector3 = hero_spots[idx]
		var gy := _find_ground_y(hp.x, hp.z)
		var sc := rng.randf_range(1.20, 1.75)
		var yaw := rng.randf() * TAU
		var base := Vector3(hp.x, gy, hp.z)
		var t_basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc * 0.78, sc * 1.15, sc * 0.78))
		birch_trunk_xf.append(Transform3D(t_basis, base + Vector3(0.0, 3.0 * sc, 0.0)))
		birch_trunk_col.append(Color(0.88, 0.86, 0.82))
		var leaf_col: Color = foliage_palette[idx % foliage_palette.size()]
		var c_basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc * 0.88, sc * 1.38, sc * 0.88))
		_append_veg(leaf_main_xf, leaf_main_col,
				Transform3D(c_basis, base + Vector3(0.0, 6.0 * sc, 0.0)), leaf_col)
		for cl in range(6):
			var off := Vector3(rng.randf_range(-1.25, 1.25), rng.randf_range(-1.4, 1.6),
					rng.randf_range(-1.25, 1.25)) * sc
			var sb := Basis(Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3)).normalized(), rng.randf() * TAU).scaled(
					Vector3(0.82, 1.12, 0.82) * sc * rng.randf_range(0.65, 0.95))
			_append_veg(leaf_side_xf, leaf_side_col,
					Transform3D(sb, base + Vector3(0.0, 5.5 * sc, 0.0) + off),
					leaf_col.darkened(rng.randf_range(0.0, 0.22)))

	# 2. Valley & hillside forest distribution
	for i in range(density):
		var angle := rng.randf() * TAU
		var radius: float = min_radius + rng.randf() * maxf(1.0, max_radius - min_radius)
		var x: float = cos(angle) * radius
		var z: float = sin(angle) * radius
		# Keep the immediate industrial apron & railway track clear of random trunks
		if absf(x) < 72.0 and absf(z - fac_z) < 56.0:
			continue
		var gy := _find_ground_y(x, z)
		if gy < -40.0:
			continue
		var scale := rng.randf_range(0.95, 1.95)
		var yaw := rng.randf() * TAU
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
		var base := Vector3(x, gy, z)
		if rng.randf() < conifer_ratio:
			pine_trunk_xf.append(Transform3D(basis, base + Vector3(0, 2.0 * scale, 0)))
			pine_trunk_col.append(Color(0.80 + rng.randf() * 0.15, 0.75 + rng.randf() * 0.15, 0.70))
			var pine_green := Color(0.038 + rng.randf() * 0.035, 0.088 + rng.randf() * 0.055, 0.030 + rng.randf() * 0.022)
			_append_veg(cone_low_xf, cone_low_col,
					Transform3D(basis, base + Vector3(0, 3.4 * scale, 0)), pine_green)
			_append_veg(cone_mid_xf, cone_mid_col,
					Transform3D(basis, base + Vector3(0, 5.3 * scale, 0)), pine_green.lightened(0.03))
			_append_veg(cone_top_xf, cone_top_col,
					Transform3D(basis, base + Vector3(0, 7.0 * scale, 0)), pine_green.lightened(0.06))
		else:
			var b_basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale * 0.80, scale * 1.1, scale * 0.80))
			birch_trunk_xf.append(Transform3D(b_basis, base + Vector3(0, 2.9 * scale, 0)))
			birch_trunk_col.append(Color(0.85 + rng.randf() * 0.10, 0.83 + rng.randf() * 0.10, 0.78 + rng.randf() * 0.10))
			var pick_idx := 0
			var roll := rng.randf()
			if roll < 0.42:
				pick_idx = 0
			elif roll < 0.72:
				pick_idx = 1
			elif roll < 0.86:
				pick_idx = 2
			elif roll < 0.94:
				pick_idx = 3
			else:
				pick_idx = 4
			var leaf_color: Color = foliage_palette[pick_idx]
			var canopy_basis := Basis(Vector3.UP, yaw).scaled(
					Vector3(scale * 0.95, scale * 1.28, scale * 0.95))
			_append_veg(leaf_main_xf, leaf_main_col,
					Transform3D(canopy_basis, base + Vector3(0, 5.8 * scale, 0)), leaf_color)
			for cl in range(4):
				var lobe := Vector3(rng.randf_range(-1.15, 1.15), rng.randf_range(-1.0, 1.2),
						rng.randf_range(-1.15, 1.15)) * scale
				var side_basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(
						Vector3(0.85, 1.10, 0.85) * scale * rng.randf_range(0.68, 0.94))
				_append_veg(leaf_side_xf, leaf_side_col,
						Transform3D(side_basis, base + Vector3(0, 5.4 * scale, 0) + lobe),
						leaf_color.darkened(rng.randf_range(0.0, 0.20)))

	# 3. Scatter low bushes across the valley (keeping immediate spawn/track clean)
	var bush_count := int(density * 0.35)
	for i in range(bush_count):
		var angle := rng.randf() * TAU
		var radius: float = min_radius * 0.85 + rng.randf() * maxf(
				1.0, max_radius - min_radius * 0.85)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if absf(x) < 75.0 and absf(z - fac_z) < 65.0:
			continue
		var gy := _find_ground_y(x, z)
		if gy < -40.0:
			continue
		var s := rng.randf_range(0.45, 0.95)
		var base := Vector3(x, gy, z)
		var tint: Color = foliage_palette[rng.randi() % 3] if rng.randf() < 0.82 else foliage_palette[4]
		for blob in range(2):
			var off := Vector3(rng.randf_range(-0.6, 0.6) * s, rng.randf_range(0.25, 0.55) * s,
					rng.randf_range(-0.6, 0.6) * s)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
					Vector3(1.0, 0.65, 1.0) * s * rng.randf_range(0.8, 1.15))
			_append_veg(bush_xf, bush_col, Transform3D(b, base + off), tint.darkened(0.12))

	var veg_shadows := QualityManagerScript.get_active_level() >= 2
	if not pine_trunk_xf.is_empty():
		add_child(_make_multimesh(pine_trunk_mesh, pine_trunk_mat, pine_trunk_xf, pine_trunk_col, veg_shadows))
	if not birch_trunk_xf.is_empty():
		add_child(_make_multimesh(birch_trunk_mesh, birch_trunk_mat, birch_trunk_xf, birch_trunk_col, veg_shadows))
	if not cone_low_xf.is_empty():
		add_child(_make_multimesh(cone_low, conifer_mat, cone_low_xf, cone_low_col, veg_shadows))
	if not cone_mid_xf.is_empty():
		add_child(_make_multimesh(cone_mid, conifer_mat, cone_mid_xf, cone_mid_col, veg_shadows))
	if not cone_top_xf.is_empty():
		add_child(_make_multimesh(cone_top, conifer_mat, cone_top_xf, cone_top_col, veg_shadows))
	if not leaf_main_xf.is_empty():
		add_child(_make_multimesh(leaf_main, leaf_mat, leaf_main_xf, leaf_main_col, veg_shadows))
	if not leaf_side_xf.is_empty():
		add_child(_make_multimesh(leaf_side, leaf_mat, leaf_side_xf, leaf_side_col, veg_shadows))
	if not bush_xf.is_empty():
		add_child(_make_multimesh(bush_mesh, bush_mat, bush_xf, bush_col, false))


func _veg_material(color: Color, roughness: float, is_foliage: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.vertex_color_use_as_albedo = true
	# The texture set shipped with the project is concrete and chain-link, not
	# bark.  Triplanar-mapping it onto the trunks was the main reason the old
	# trees looked dirty, so the bark is now a clean solid colour with a
	# vertically stretched normal map for relief.
	if not is_foliage and QualityManagerScript.get_active_level() > 0 \
			and ResourceLoader.exists("res://Assets/textures/NormalMap.png"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://Assets/textures/NormalMap.png")
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(2.2, 0.30, 2.2)
		mat.normal_scale = 0.75
	return mat


func _append_veg(transforms: Array[Transform3D], colors: Array[Color],
		xf: Transform3D, color: Color) -> void:
	transforms.append(xf)
	colors.append(color)


func _spawn_destructible_buildings(count: int, radius_min: float,
		radius_max: float) -> void:
	if count <= 0:
		return
	if QualityManager.get_active_level() == QualityManager.Level.LOW:
		count = maxi(1, int(count * 0.5))
	var colors := [Color(0.46, 0.43, 0.38), Color(0.38, 0.37, 0.40),
			Color(0.50, 0.45, 0.36)]
	var centre := Vector2(_mission_offset.x, 90.0 + _mission_offset.z)
	var water := _map_water_level()
	for i in range(count):
		var x := 0.0
		var z := 0.0
		var gy := 0.0
		var placed := false
		for _try in range(24):
			var angle := randf() * TAU
			var radius := randf_range(radius_min, radius_max)
			x = centre.x + cos(angle) * radius
			z = centre.y + sin(angle) * radius
			if absf(x) > MAP_GROUND_SAFE or absf(z) > MAP_GROUND_SAFE:
				continue
			var h := _terrain_height_at(x, z)
			if h < water + 1.2:
				continue
			gy = _find_ground_y(x, z)
			if absf(gy - h) > 3.0:
				continue
			placed = true
			break
		if not placed:
			continue
		var building: DestructibleBuilding = DESTRUCTIBLE.new()
		building.configure(Vector3(randf_range(14.0, 24.0), 0.0,
				randf_range(14.0, 24.0)), randi_range(3, 6), colors[i % 3])
		add_child(building)
		building.global_position = Vector3(x, gy, z)
		building.destroyed.connect(_on_building_destroyed)


func _on_building_destroyed(points: int) -> void:
	_score += points
	if Global.play_mode == Global.PlayMode.COMBAT:
		var combat := get_node_or_null("CombatSystem")
		if combat != null and combat.has_method("add_bonus_score"):
			combat.call("add_bonus_score", points, _txt("БУДІВЛЮ ЗРУЙНОВАНО", "STRUCTURE DESTROYED"))
	else:
		_set_flash("%s  +%d" % [_txt("Будівлю зруйновано", "Structure destroyed"), points])
	_try_auto_refill_ammo()
	_register_kill_streak()


func _try_auto_refill_ammo() -> void:
	# A strike consumes the aircraft. A kill may replenish stores only
	# on a surviving craft, never during the detonation/respawn interval.
	if _airframe_consumed_this_life or _mission_finished:
		return
	if GameSettings == null or not GameSettings.is_auto_refill_ammo_enabled():
		return
	var d := get_node_or_null("Drone")
	var played_sfx := false
	if _weapon_controller != null and is_instance_valid(_weapon_controller) \
			and _weapon_controller.has_method("refill_ammo"):
		if bool(_weapon_controller.call("refill_ammo", false)):
			played_sfx = true
	var p := DroneCatalog.preset(Global.drone_preset)
	var preset_ammo := int(p.get("payload", 0))
	if not _has_mounted_weapon() and (bool(p.get("combat", false)) or preset_ammo > 0):
		_payload_dropped = false
		_payload_ammo_left = maxi(preset_ammo, 1)
		if _heavy_bomber and _fpv_payload != null and is_instance_valid(_fpv_payload):
			_bomb_nodes.clear()
			for child in _fpv_payload.get_children():
				if child is Node3D and String(child.name).begins_with("Bomb_"):
					(child as Node3D).visible = true
					_bomb_nodes.append(child as Node3D)
			_payload_ammo_left = _bomb_nodes.size()
		elif _fpv_payload != null and is_instance_valid(_fpv_payload) and not _has_mounted_weapon():
			_fpv_payload.transform = _payload_rest
			var show_refill_wh := _has_hanging_warhead()
			_fpv_payload.visible = show_refill_wh
			_set_warhead_meshes_visible(show_refill_wh)
		var cs := get_node_or_null("CombatSystem")
		if cs != null:
			cs.set("ammo", _payload_ammo_left)
			if cs.has_method("_update_hud"):
				cs.call("_update_hud")
		if d != null and d.has_method("refill_payload"):
			d.call("refill_payload", true)
		if TouchControls != null and TouchControls.has_method("_sync_payload_buttons"):
			TouchControls.call("_sync_payload_buttons")
		if not played_sfx:
			CombatSfxScript.play_ammo_refill(d if d != null else self)
			played_sfx = true
	if played_sfx:
		_set_flash(_txt("БОЄЗАПАС ПОПОВНЕНО", "AMMO REFILLED"))
		_update_hud()


func _register_kill_streak() -> void:
	_kill_streak += 1
	_kill_streak_timer = 12.0
	if _kill_streak >= 2:
		var bonus := 50 * _kill_streak
		_score += bonus
		var cs := get_node_or_null("CombatSystem")
		if cs != null and cs.get("score") != null:
			cs.set("score", (int(cs.get("score")) if cs.get("score") != null else 0) + bonus)
		_set_flash(_txt("★ СЕРІЯ ×%d! +%d", "★ STREAK ×%d! +%d") % [_kill_streak, bonus])


# ------------------------------------------------------------------ HUD
func _get_hud_safe_insets() -> Dictionary:
	var vp_size := _hud_viewport_size()
	var unified := HudLayoutManagerScript.get_safe_insets(vp_size)
	var insets := {
		"left": unified.x,
		"top": unified.y,
		"right": unified.z,
		"bottom": unified.w,
	}
	if DisplayServer.get_name() == "headless":
		return insets
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or vp_size.x <= 0.0 or vp_size.y <= 0.0 or safe.size.x <= 0 or safe.size.y <= 0:
		return insets
	var sx := vp_size.x / float(win.x)
	var sy := vp_size.y / float(win.y)
	insets["left"] = maxf(unified.x, clampf(float(safe.position.x) * sx, 0.0, 96.0))
	insets["top"] = maxf(unified.y, clampf(float(safe.position.y) * sy, 0.0, 96.0))
	insets["right"] = maxf(unified.z, clampf(float(win.x - safe.end.x) * sx, 0.0, 96.0))
	insets["bottom"] = maxf(unified.w, clampf(float(win.y - safe.end.y) * sy, 0.0, 96.0))
	return insets


func _make_hud_icon(icon_id: String, icon_size: Vector2, tint: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = icon_size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = FpvIconsScript.get_icon(icon_id, Color.WHITE)
	rect.modulate = tint
	return rect
func _setup_hud() -> void:
	_touch_controls = get_node_or_null("/root/TouchControls")
	var touch_enabled: bool = _touch_controls != null \
			and (_touch_controls.get("enabled") == true)
	_hud = CanvasLayer.new()
	_hud.layer = 12
	add_child(_hud)
	_stick_overlay = StickOverlayScript.new()
	_stick_overlay.name = "StickOverlay"
	_hud.add_child(_stick_overlay)
	if _touch_controls != null:
		var mode_cb := Callable(self, "_on_touch_mode_changed")
		if not _touch_controls.is_connected("mode_changed", mode_cb):
			_touch_controls.connect("mode_changed", mode_cb)
	_stick_overlay.visible = not (touch_enabled \
			and (_touch_controls.get("touch_mode") == true))
	if not GameSettings.hud_config_updated.is_connected(_apply_stick_overlay):
		GameSettings.hud_config_updated.connect(_apply_stick_overlay)
	if not GameSettings.hud_config_updated.is_connected(_on_hud_config_rig_updated):
		GameSettings.hud_config_updated.connect(_on_hud_config_rig_updated)
	if is_instance_valid(Global) and not Global.hud_layout_changed.is_connected(apply_hud_customization):
		Global.hud_layout_changed.connect(apply_hud_customization)
	var hud_vp := get_viewport()
	if hud_vp != null and not hud_vp.size_changed.is_connected(apply_hud_customization):
		hud_vp.size_changed.connect(apply_hud_customization)
	var safe := _get_hud_safe_insets()
	var safe_l := float(safe["left"])
	var safe_r := float(safe["right"])
	var safe_t := float(safe["top"])
	var safe_b := float(safe["bottom"])
	_diag = Label.new()
	_diag.add_theme_font_size_override("font_size", 17)
	_diag.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	_diag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_diag.add_theme_constant_override("outline_size", 3)
	_diag.position = Vector2(26 + safe_l, 300 + safe_t)
	_diag.visible = false
	_hud.add_child(_diag)
	_perf_debug_panel = PanelContainer.new()
	_perf_debug_panel.name = "PerfDebugOverlay"
	_perf_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_debug_panel.anchor_left = 0.5
	_perf_debug_panel.anchor_right = 0.5
	_perf_debug_panel.anchor_top = 1.0
	_perf_debug_panel.anchor_bottom = 1.0
	_perf_debug_panel.offset_left = -310.0
	_perf_debug_panel.offset_right = 310.0
	_perf_debug_panel.offset_top = -(38.0 + safe_b)
	_perf_debug_panel.offset_bottom = -(8.0 + safe_b)
	var dbg_sb := StyleBoxFlat.new()
	dbg_sb.bg_color = Color(0.02, 0.035, 0.03, 0.84)
	dbg_sb.border_color = Color(0.28, 0.92, 0.55, 0.85)
	dbg_sb.set_border_width_all(1)
	dbg_sb.set_corner_radius_all(6)
	dbg_sb.content_margin_left = 10
	dbg_sb.content_margin_right = 10
	dbg_sb.content_margin_top = 3
	dbg_sb.content_margin_bottom = 3
	_perf_debug_panel.add_theme_stylebox_override("panel", dbg_sb)
	_perf_debug_panel.visible = _is_perf_debug_overlay_enabled()
	_perf_debug_label = Label.new()
	_perf_debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perf_debug_label.add_theme_font_size_override("font_size", 12)
	_perf_debug_label.add_theme_color_override("font_color", Color(0.68, 1.0, 0.78, 0.98))
	_perf_debug_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_perf_debug_label.add_theme_constant_override("outline_size", 2)
	_perf_debug_panel.add_child(_perf_debug_label)
	_hud.add_child(_perf_debug_panel)
	var hud_card := PanelContainer.new()
	hud_card.name = "MissionBadgeRow"
	hud_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_card.position = Vector2(22 + safe_l, 114 + safe_t)
	hud_card.custom_minimum_size = Vector2(316, 76)
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.055, 0.058, 0.064, 0.84)
	badge_sb.border_color = VoltThemeScript.YELLOW_BORDER
	badge_sb.border_width_left = 3
	badge_sb.border_width_top = 1
	badge_sb.border_width_right = 1
	badge_sb.border_width_bottom = 1
	badge_sb.set_corner_radius_all(8)
	badge_sb.content_margin_left = 10
	badge_sb.content_margin_right = 10
	badge_sb.content_margin_top = 6
	badge_sb.content_margin_bottom = 6
	badge_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	badge_sb.shadow_size = 6
	badge_sb.shadow_offset = Vector2(0, 2)
	hud_card.add_theme_stylebox_override("panel", badge_sb)
	_hud.add_child(hud_card)

	var hud_row := HBoxContainer.new()
	hud_row.name = "MissionBadgeInner"
	hud_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_row.add_theme_constant_override("separation", 7)
	hud_card.add_child(hud_row)
	var wing_icon := _make_hud_icon("icon_wing_emblem", Vector2(18, 18), VoltThemeScript.YELLOW)
	wing_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hud_row.add_child(wing_icon)
	_hud_label = Label.new()
	_hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hud_mono := VoltThemeScript.font_mono()
	if hud_mono != null:
		_hud_label.add_theme_font_override("font", hud_mono)
	_hud_label.add_theme_font_size_override("font_size", 13)
	_hud_label.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	_hud_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.92))
	_hud_label.add_theme_constant_override("outline_size", 2)
	_hud_label.clip_text = true
	_hud_label.visible = true
	hud_row.add_child(_hud_label)
	# Non-overlapping centered stack for flash banners, arm/nav cue, threat alert, and ELRS status.
	_top_banner_stack = VBoxContainer.new()
	_top_banner_stack.name = "TopBannerStack"
	_top_banner_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_banner_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	_top_banner_stack.add_theme_constant_override("separation", 5)
	_top_banner_stack.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_banner_stack.offset_left = 360.0 + safe_l
	_top_banner_stack.offset_right = -(310.0 + safe_r)
	_top_banner_stack.offset_top = 10.0 + safe_t
	_top_banner_stack.offset_bottom = 112.0 + safe_t
	_hud.add_child(_top_banner_stack)
	var banner_sb := StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.055, 0.058, 0.064, 0.86)
	banner_sb.border_color = VoltThemeScript.YELLOW_BORDER
	banner_sb.set_border_width_all(1)
	banner_sb.border_width_left = 3
	banner_sb.set_corner_radius_all(8)
	banner_sb.content_margin_left = 14
	banner_sb.content_margin_right = 14
	banner_sb.content_margin_top = 6
	banner_sb.content_margin_bottom = 6
	banner_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	banner_sb.shadow_size = 8
	banner_sb.shadow_offset = Vector2(0, 2)
	_hud_message = Label.new()
	var banner_font := VoltThemeScript.font_ui_bold()
	if banner_font != null:
		_hud_message.add_theme_font_override("font", banner_font)
	_hud_message.add_theme_font_size_override("font_size", 16)
	_hud_message.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	_hud_message.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.90))
	_hud_message.add_theme_constant_override("outline_size", 2)
	_hud_message.add_theme_stylebox_override("normal", banner_sb)
	_hud_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_message.visible = false
	_top_banner_stack.add_child(_hud_message)
	# Persistent air-raid banner for the cruise-missile intercept wave warnings.
	_intercept_warning_label = Label.new()
	_intercept_warning_label.add_theme_font_size_override("font_size", 26)
	_intercept_warning_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22))
	_intercept_warning_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.98))
	_intercept_warning_label.add_theme_constant_override("outline_size", 7)
	_intercept_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intercept_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intercept_warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intercept_warning_label.visible = false
	_top_banner_stack.add_child(_intercept_warning_label)
	var nav_sb := StyleBoxFlat.new()
	nav_sb.bg_color = Color(0.055, 0.058, 0.064, 0.82)
	nav_sb.border_color = Color(1.0, 0.882, 0.0, 0.50)
	nav_sb.set_border_width_all(1)
	nav_sb.border_width_left = 3
	nav_sb.set_corner_radius_all(8)
	nav_sb.content_margin_left = 12
	nav_sb.content_margin_right = 12
	nav_sb.content_margin_top = 4
	nav_sb.content_margin_bottom = 4
	nav_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	nav_sb.shadow_size = 6
	nav_sb.shadow_offset = Vector2(0, 2)
	_nav_marker = Label.new()
	if hud_mono != null:
		_nav_marker.add_theme_font_override("font", hud_mono)
	_nav_marker.add_theme_font_size_override("font_size", 14)
	_nav_marker.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_nav_marker.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.90))
	_nav_marker.add_theme_constant_override("outline_size", 2)
	_nav_marker.add_theme_stylebox_override("normal", nav_sb)
	_nav_marker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_nav_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_marker.visible = false
	_top_banner_stack.add_child(_nav_marker)
	_threat_indicator = Label.new()
	_threat_indicator.add_theme_font_size_override("font_size", 17)
	_threat_indicator.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25, 0.98))
	_threat_indicator.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_threat_indicator.add_theme_constant_override("outline_size", 4)
	_threat_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_threat_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threat_indicator.visible = false
	_top_banner_stack.add_child(_threat_indicator)
	# iOS / WiFi ELRS touch helpers.  The Pocket's CH5 switch also maps to
	# toggle_arm; the button is a fallback for a phone without a radio.
	if ElrsWifiInput.enabled or touch_enabled or (BluetoothControllerInput != null and BluetoothControllerInput.is_active()):
		_elrs_status_label = Label.new()
		_elrs_status_label.add_theme_font_size_override("font_size", 15)
		_elrs_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.72, 0.95))
		_elrs_status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_elrs_status_label.add_theme_constant_override("outline_size", 4)
		_elrs_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_elrs_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var init_elrs: String = str(ElrsWifiInput.get_display_status(_is_en()).get("text", ElrsWifiInput.status_text)) \
				if ElrsWifiInput.has_method("get_display_status") else ElrsWifiInput.status_text
		if not ElrsWifiInput.is_stream_active() and BluetoothControllerInput != null and BluetoothControllerInput.is_active():
			init_elrs = str(BluetoothControllerInput.get_display_status(_is_en()).get("text", BluetoothControllerInput.status_text))
		_elrs_status_label.text = init_elrs
		_elrs_status_last_text = init_elrs
		_elrs_status_timer = 2.5
		_elrs_status_label.visible = not init_elrs.is_empty()
		_top_banner_stack.add_child(_elrs_status_label)
	_radio_subtitle_panel = PanelContainer.new()
	_radio_subtitle_panel.name = "RadioSubtitlePanel"
	_radio_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio_subtitle_panel.custom_minimum_size = Vector2(360.0, 44.0)
	_radio_subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_radio_subtitle_panel.offset_left = -280.0
	_radio_subtitle_panel.offset_right = 280.0
	_radio_subtitle_panel.offset_top = safe_t + 114.0
	_radio_subtitle_panel.offset_bottom = safe_t + 158.0
	var r_sb := StyleBoxFlat.new()
	r_sb.bg_color = Color(0.03, 0.07, 0.08, 0.82)
	r_sb.border_color = Color(0.22, 0.91, 1.0, 0.48)
	r_sb.set_border_width_all(1)
	r_sb.border_width_left = 4
	r_sb.set_corner_radius_all(3)
	r_sb.content_margin_left = 12
	r_sb.content_margin_right = 12
	r_sb.content_margin_top = 6
	r_sb.content_margin_bottom = 6
	_radio_subtitle_panel.add_theme_stylebox_override("panel", r_sb)
	_radio_subtitle_panel.visible = false
	_hud.add_child(_radio_subtitle_panel)
	var radio_hbox := HBoxContainer.new()
	radio_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radio_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	radio_hbox.add_theme_constant_override("separation", 8)
	_radio_subtitle_panel.add_child(radio_hbox)
	radio_hbox.add_child(_make_hud_icon("icon_signal_link", Vector2(18, 18), Color(0.22, 0.91, 1.0, 0.95)))
	_radio_subtitle = Label.new()
	_radio_subtitle.add_theme_font_size_override("font_size", 17)
	_radio_subtitle.add_theme_color_override("font_color", Color(0.78, 1.0, 0.88, 0.98))
	_radio_subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_radio_subtitle.add_theme_constant_override("outline_size", 4)
	_radio_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_radio_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	_radio_subtitle.clip_text = true
	_radio_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_radio_subtitle.custom_minimum_size = Vector2(200.0, 26.0)
	_radio_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radio_hbox.add_child(_radio_subtitle)
	_setup_telemetry()
	_setup_weapon_reticle()
	_build_results()
	_build_chain_briefing()
	if Global.play_mode == Global.PlayMode.TUTORIAL and _flight_school != null:
		_flight_school.setup_hud(_hud)
	if Global.play_mode == Global.PlayMode.TRAINING and _combat_training != null \
			and is_instance_valid(_combat_training):
		_combat_training.setup_hud(_hud)
	apply_hud_customization()


func _terrain_y(x: float, z: float) -> float:
	if _is_authored_glb_map():
		return _find_ground_y(x, z)
	if frontline_map != "":
		var builder = load("res://scripts/util/frontline_terrain.gd")
		if builder != null:
			return builder.height_at(frontline_map, x, z)
	return _ground_y


func _setup_reb() -> void:
	if _reb != null:
		return
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var reb := RebSystem.new()
	reb.name = "RebSystem"
	reb.use_own_position_as_home = false
	reb.home_position = Vector3(d.global_position.x, _ground_y, d.global_position.z)
	reb.base_range_m = maxf(680.0, MAP_FLIGHT_BOUND * 2.2)
	add_child(reb)
	_reb = reb
	if frontline_map == "uman" \
			or (Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training):
		reb.unlimited_freestyle = true
		if not reb.failsafe_changed.is_connected(_on_reb_failsafe):
			reb.failsafe_changed.connect(_on_reb_failsafe)
		return
	# EW laydown per map: one omnidirectional trench dome (150-250 m) and one
	# directional station covering the attack approach.  Positions are snapped
	# to the procedural terrain so the masts always sit on the ground.
	var domes: Array = []
	match frontline_map:
		"promzona_plavni":
			domes = [
				{"p": Vector2(-280, 220), "r": 290.0, "s": 0.88, "dir": false, "yaw": 0.0, "fov": 70.0},
				{"p": Vector2(280, -340), "r": 300.0, "s": 0.86, "dir": true, "yaw": -155.0, "fov": 82.0},
			]
		"lis_forest_freestyle":
			domes = [
				{"p": Vector2(-150, -90), "r": 205.0, "s": 0.85, "dir": false, "yaw": 0.0, "fov": 75.0},
				{"p": Vector2(165, 70), "r": 225.0, "s": 0.90, "dir": true, "yaw": -140.0, "fov": 80.0},
			]
		"airport":
			domes = [
				{"p": Vector2(-260, -420), "r": 255.0, "s": 0.85, "dir": false, "yaw": 0.0, "fov": 75.0},
				{"p": Vector2(260, -160), "r": 270.0, "s": 0.90, "dir": true, "yaw": -145.0, "fov": 80.0},
			]
		"ruins":
			domes = [
				{"p": Vector2(-35, -30), "r": 185.0, "s": 0.84, "dir": false, "yaw": 0.0, "fov": 75.0},
				{"p": Vector2(115, 72), "r": 205.0, "s": 0.88, "dir": true, "yaw": -145.0, "fov": 80.0},
			]
		"village":
			domes = [
				{"p": Vector2(-52, -68), "r": 120.0, "s": 0.80, "dir": false, "yaw": 0.0, "fov": 70.0},
				{"p": Vector2(138, 56), "r": 148.0, "s": 0.90, "dir": true, "yaw": -140.0, "fov": 80.0},
			]
		"industrial":
			domes = [
				{"p": Vector2(105, -36), "r": 158.0, "s": 0.88, "dir": false, "yaw": 0.0, "fov": 70.0},
				{"p": Vector2(-135, -78), "r": 135.0, "s": 0.82, "dir": true, "yaw": 55.0, "fov": 75.0},
			]
		"wetlands":
			domes = [
				{"p": Vector2(0, -74), "r": 145.0, "s": 0.86, "dir": false, "yaw": 0.0, "fov": 70.0},
				{"p": Vector2(135, -108), "r": 135.0, "s": 0.84, "dir": true, "yaw": -160.0, "fov": 85.0},
			]
		_:
			domes = [
				{"p": Vector2(-115, -92), "r": 128.0, "s": 0.78, "dir": false, "yaw": 0.0, "fov": 70.0},
				{"p": Vector2(128, 72), "r": 155.0, "s": 0.90, "dir": true, "yaw": -135.0, "fov": 75.0},
			]
	for dome in domes:
		var p: Vector2 = dome["p"]
		reb.add_ew_dome(Vector3(p.x, _terrain_y(p.x, p.y), p.y),
				float(dome["r"]), float(dome["s"]), bool(dome["dir"]),
				deg_to_rad(float(dome["yaw"])), float(dome["fov"]))
	if Global.play_mode == Global.PlayMode.COMBAT and Global.special_mission == 0:
		if Global.combat_mission == 2:
			reb.add_ew_dome(Vector3(58.0, _terrain_y(58.0, 10.0), 10.0), 118.0, 0.78, true,
					deg_to_rad(-165.0), 80.0)
		elif Global.combat_mission >= 3:
			reb.add_ew_dome(Vector3(0.0, _terrain_y(0.0, -148.0), -148.0), 165.0, 0.95, true,
					deg_to_rad(0.0), 90.0)
	if Global.special_mission in [6, 9]:
		# EW breach: a deliberately dense corridor within compact arena bounds.
		reb.add_ew_dome(Vector3(-48.0, _terrain_y(-48.0, -35.0), -35.0),
				155.0, 0.95, false)
		reb.add_ew_dome(Vector3(65.0, _terrain_y(65.0, -88.0), -88.0),
				145.0, 0.90, true, deg_to_rad(35.0), 85.0)
	if not reb.failsafe_changed.is_connected(_on_reb_failsafe):
		reb.failsafe_changed.connect(_on_reb_failsafe)


func _on_reb_failsafe(active: bool) -> void:
	if active:
		_set_flash("FAILSAFE — ВТРАЧЕНО ЗВ'ЯЗОК")
	else:
		_set_flash("ЗВ'ЯЗОК ВІДНОВЛЕНО")


## Initializes Tactical Operations 2.0 systems: BattlefieldDirector,
## Physical FLIR ThermalVisionSystem, Dynamic DayNightCycle, and Friendly Relay UAV.
func _setup_tactical_ops_v21() -> void:
	if _battlefield_director == null or not is_instance_valid(_battlefield_director):
		_battlefield_director = BattlefieldDirectorScript.new()
		_battlefield_director.name = "BattlefieldDirector"
		add_child(_battlefield_director)
		_battlefield_director.bda_reported.connect(_on_battlefield_bda)
		_battlefield_director.radar_link_severed.connect(_on_radar_link_severed)
	if _day_night_cycle == null or not is_instance_valid(_day_night_cycle):
		_day_night_cycle = DayNightCycleScript.new()
		_day_night_cycle.name = "DayNightCycle"
		add_child(_day_night_cycle)
		_day_night_cycle.bind_scene(self)
	if _thermal_vision == null or not is_instance_valid(_thermal_vision):
		_thermal_vision = ThermalVisionSystemScript.new()
		_thermal_vision.name = "ThermalVisionSystem"
		add_child(_thermal_vision)
	# Deploy Friendly High-Altitude Relay UAV in Combat mode
	if Global.play_mode == Global.PlayMode.COMBAT and (_relay_drone == null or not is_instance_valid(_relay_drone)):
		_relay_drone = FriendlyRelayDroneScript.new()
		_relay_drone.name = "FriendlyRelayDrone"
		add_child(_relay_drone)
		_relay_drone.configure_orbit(Vector3.ZERO, 95.0, 115.0, 0.20, 820.0)
		if _reb != null and is_instance_valid(_reb):
			_reb.relay_node = _relay_drone
			if not _reb.relay_state_changed.is_connected(_on_relay_state_changed):
				_reb.relay_state_changed.connect(_on_relay_state_changed)
	# Spawn a Mobile EW Jamming Truck in mid/high campaign sorties or EW Breach ops
	# (OP-14 spawns its own HVT ew_truck inside _setup_special_recon_strike).
	if Global.play_mode == Global.PlayMode.COMBAT \
			and ((Global.special_mission == 0 and Global.combat_mission >= 2) \
			or Global.special_mission in [6, 9]):
		_add_vehicle(Vehicle.Kind.TRUCK, _ew_truck_route(), 5.8, true, false, 0.0, true, "ew_truck")


func _ew_truck_route() -> Array:
	return [
		Vector3(-92.0, 0.0, -45.0), Vector3(88.0, 0.0, -58.0),
	]


func _recon_strike_specs() -> Dictionary:
	return {
		"tank": [Vector3(-96.0, 0.0, 28.0), Vector3(-35.0, 0.0, -28.0)],
		"sam": [Vector3(82.0, 0.0, 42.0), Vector3(45.0, 0.0, -48.0)],
		"ew": [Vector3(-18.0, 0.0, -68.0), Vector3(62.0, 0.0, -68.0)],
		"g1": Vector3(-62.0, 0.0, 18.0),
		"g2": Vector3(58.0, 0.0, 16.0),
	}


func _setup_special_recon_strike() -> void:
	var hvts: Array[Node3D] = []
	var specs := _recon_strike_specs()
	var tank_pts: Array = specs.get("tank", [Vector3(-96.0, 0.0, 28.0), Vector3(-35.0, 0.0, -28.0)])
	var sam_pts: Array = specs.get("sam", [Vector3(82.0, 0.0, 42.0), Vector3(45.0, 0.0, -48.0)])
	var ew_pts: Array = specs.get("ew", [Vector3(-18.0, 0.0, -68.0), Vector3(62.0, 0.0, -68.0)])
	_add_vehicle(Vehicle.Kind.TANK, tank_pts, 5.2, true, true)
	_add_vehicle(Vehicle.Kind.SAM, sam_pts, 5.5, true, true)
	_add_vehicle(Vehicle.Kind.TRUCK, ew_pts, 5.5, true, true, 0.0, true, "ew_truck")
	# Add C-UAS anti-drone guards (shotgunner + EW rifle operator)
	var g1: Vector3 = specs.get("g1", Vector3(-62.0, 0.0, 18.0))
	var g2: Vector3 = specs.get("g2", Vector3(58.0, 0.0, 16.0))
	_add_mission_infantry(g1, Vector3(1.0, 0.0, 0.0), 10.0, 1.3, false, "shotgun")
	_add_mission_infantry(g2, Vector3(-1.0, 0.0, 0.0), 10.0, 1.2, false, "ew_rifle")

	for node in get_tree().get_nodes_in_group("primary_combat_target"):
		if node is Node3D and is_instance_valid(node):
			hvts.append(node as Node3D)
	if _recon_strike_chain == null or not is_instance_valid(_recon_strike_chain):
		_recon_strike_chain = ReconStrikeChainScript.new()
		_recon_strike_chain.name = "ReconStrikeChain"
		_recon_strike_chain.add_to_group("recon_strike_chain")
		add_child(_recon_strike_chain)
		_recon_strike_chain.target_marked.connect(func(_t: Node3D, m: int, tot: int) -> void:
			_set_flash(_txt("РОЗВІДКА: ЦІЛЬ ПОЗНАЧЕНО (%d/%d)", "RECON: HVT MARKED (%d/%d)") % [m, tot])
		)
		_recon_strike_chain.phase_changed.connect(func(ph: int) -> void:
			if ph == ReconStrikeChainScript.Phase.STRIKE:
				_set_flash(_txt("ФАЗА «УДАР»: ЗНИЩІТЬ УСІ ПОЗНАЧЕНІ HVT!", "STRIKE PHASE: ENGAGE ALL MARKED HVTs!"))
		)
		_recon_strike_chain.chain_completed.connect(func(summary: Dictionary) -> void:
			_score += int(summary.get("bonus_score", 650))
			_set_flash(_txt("ЛАНЦЮЖОК «РОЗВІДКА → УДАР» ЗАВЕРШЕНО! +650", "RECON -> STRIKE CHAIN COMPLETE! +650"))
		)
	var drone_n := get_node_or_null("Drone") as Node3D
	var cam_n := get_viewport().get_camera_3d() if get_viewport() != null else null
	_recon_strike_chain.start_chain(drone_n, hvts, cam_n)


func _on_battlefield_bda(_unit: Node, bda: Dictionary) -> void:
	var sub := str(bda.get("subsystem_effect", ""))
	if not sub.is_empty():
		_set_flash(ArmorHitboxScript.format_bda_toast(bda, MenuUI.is_english()))
	match sub:
		"MOBILITY_KILL", "ENGINE_FIRE":
			CareerProgressionScript.increment_stat("bda_engine_hits", 1, true)
			ContractManagerScript.report_event("bda_weakspot", 1)
		"AMMO_COOKOFF":
			CareerProgressionScript.increment_stat("bda_ammo_cookoffs", 1, true)
			ContractManagerScript.report_event("bda_weakspot", 1)
		"CAGE_BREACHED":
			CareerProgressionScript.increment_stat("bda_cage_breaches", 1, true)
			ContractManagerScript.report_event("cage_breach", 1)
		"OPTICS_DESTROYED":
			CareerProgressionScript.increment_stat("bda_optics_kills", 1, true)
			ContractManagerScript.report_event("optics_disable", 1)


func _on_radar_link_severed(_src: String) -> void:
	_set_flash(_txt("РЛС-ЦІЛЕВКАЗАННЯ ВОРОГА ПОРУШЕНО!", "ENEMY RADAR HANDOFF SEVERED!"))


func _on_relay_state_changed(active: bool) -> void:
	if active:
		CareerProgressionScript.increment_stat("relay_sorties", 1, true)
		ContractManagerScript.report_event("relay_active", 1)
		_set_flash(_txt("РЕТРАНСЛЯТОР LOS АКТИВНИЙ — ЗВ'ЯЗОК СТАБІЛЬНИЙ", "FRIENDLY RELAY LOS ACTIVE — LINK BRIDGED"))


func cycle_time_of_day() -> String:
	if _day_night_cycle == null or not is_instance_valid(_day_night_cycle):
		return ""
	_day_night_cycle.cycle_preset()
	var lbl: String = _day_night_cycle.get_preset_label(MenuUI.is_english())
	if _vision_material != null:
		_vision_material.set_shader_parameter("night_gain", _day_night_cycle.computed_night_gain)
	_set_flash((_txt("ЧАС ДОБИ: ", "TIME OF DAY: ")) + lbl)
	return lbl


func get_time_of_day_label(is_en: bool) -> String:
	if _day_night_cycle != null and is_instance_valid(_day_night_cycle):
		return _day_night_cycle.get_preset_label(is_en)
	return "DAY (13:00)" if is_en else "ДЕНЬ (13:00)"


func trigger_fhss_frequency_hop() -> Dictionary:
	if _reb == null or not is_instance_valid(_reb) or not _reb.has_method("trigger_frequency_hop"):
		return {"ok": false}
	var res: Dictionary = _reb.call("trigger_frequency_hop") as Dictionary
	if bool(res.get("ok", false)):
		CareerProgressionScript.increment_stat("fhss_hops", 1, true)
		ContractManagerScript.report_event("fhss_hop", 1)
		_set_flash(_txt("FHSS СТРИБОК ЧАСТОТИ → %s (ЗАХИСТ РЕБ 10с)", "FHSS HOP → %s (EW SHIELD 10s)") % str(res.get("band", "")))
	else:
		_set_flash(_txt("FHSS ПЕРЕЗАРЯДКА: %.0fс", "FHSS COOLDOWN: %.0fs") % float(res.get("cooldown", 0.0)))
	return res


func notify_weapon_hit(killed: bool = false, wounded: bool = false, payload: bool = false) -> void:
	if _mission_finished:
		return
	if payload:
		_payload_hits += 1
	_weapon_hit_killed = killed
	_weapon_hit_timer = 0.28 if killed else 0.18
	if _hit_status != null:
		var text := _txt("ЗНИЩЕНО", "DESTROYED") if killed else _txt("ВРАЖЕНО", "HIT")
		if killed and wounded:
			text += _txt(" · ІНШІ ВРАЖЕНО", " · OTHERS HIT")
		_hit_status.text = text
		_hit_status.show()
		_hit_status_timer.start()
	if _weapon_reticle != null and is_instance_valid(_weapon_reticle):
		_weapon_reticle.queue_redraw()


func _setup_weapon_reticle() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	if _weapon_reticle != null and is_instance_valid(_weapon_reticle):
		return
	_weapon_reticle = Control.new()
	_weapon_reticle.name = "WeaponReticle"
	_weapon_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_weapon_reticle.draw.connect(_draw_weapon_reticle)
	_hud.add_child(_weapon_reticle)
	_hit_status = Label.new()
	_hit_status.name = "HitStatus"
	_hit_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_status.add_theme_font_override("font", VoltThemeScript.font_mono())
	_hit_status.add_theme_font_size_override("font_size", 24)
	_hit_status.add_theme_constant_override("outline_size", 6)
	_hit_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_weapon_reticle.add_child(_hit_status)
	_hit_status.set_anchors_preset(Control.PRESET_CENTER)
	_hit_status.offset_left = -240.0
	_hit_status.offset_right = 240.0
	_hit_status.offset_top = 42.0
	_hit_status.offset_bottom = 84.0
	_hit_status.hide()
	_hit_status_timer = Timer.new()
	_hit_status_timer.one_shot = true
	_hit_status_timer.wait_time = 1.2
	_hit_status_timer.timeout.connect(_hit_status.hide)
	_hit_status.add_child(_hit_status_timer)


func _draw_weapon_reticle() -> void:
	if _weapon_reticle == null or not is_instance_valid(_weapon_reticle):
		return
	if not _osd_visible:
		return
	if camera != null and camera.name != "FPVCamera":
		return
	var has_weapon := _has_mounted_weapon()
	if not has_weapon and _weapon_hit_timer <= 0.0:
		return
	var c := _weapon_reticle.size * 0.5
	if has_weapon:
		var wid := str(_weapon_controller.call("get_weapon_id")) if (_weapon_controller != null and _weapon_controller.has_method("get_weapon_id")) else "none"
		var bloom := float(_weapon_controller.call("get_crosshair_bloom")) if (_weapon_controller != null and _weapon_controller.has_method("get_crosshair_bloom")) else 0.0
		var gap := (10.0 if wid == "shotgun" else 6.0) + bloom * 18.0
		var tick := 8.0
		var col := Color(1.0, 0.90, 0.36, 0.88)
		var shadow := Color(0.0, 0.0, 0.0, 0.72)
		if wid == "shotgun":
			var spread_r := 16.0 + bloom * 14.0
			_weapon_reticle.draw_arc(c, spread_r, 0.0, TAU, 36, shadow, 3.8, true)
			_weapon_reticle.draw_arc(c, spread_r, 0.0, TAU, 36, Color(1.0, 0.90, 0.36, 0.86), 1.9, true)
		for off in [Vector2(1.0, 1.0), Vector2.ZERO]:
			var k: Color = shadow if off != Vector2.ZERO else col
			var w := 3.8 if off != Vector2.ZERO else 2.2
			_weapon_reticle.draw_line(c + off + Vector2(-gap - tick, 0), c + off + Vector2(-gap, 0), k, w)
			_weapon_reticle.draw_line(c + off + Vector2(gap, 0), c + off + Vector2(gap + tick, 0), k, w)
			_weapon_reticle.draw_line(c + off + Vector2(0, -gap - tick), c + off + Vector2(0, -gap), k, w)
			_weapon_reticle.draw_line(c + off + Vector2(0, gap), c + off + Vector2(0, gap + tick), k, w)
		_weapon_reticle.draw_circle(c, 3.0, shadow)
		_weapon_reticle.draw_circle(c, 2.2, col)
	if _weapon_hit_timer > 0.0:
		var a := clampf(_weapon_hit_timer / (0.28 if _weapon_hit_killed else 0.18), 0.0, 1.0)
		var hcol := Color(1.0, 0.15, 0.14, a) if _weapon_hit_killed else Color(1.0, 1.0, 1.0, a)
		var hshadow := Color(0.0, 0.0, 0.0, 0.78 * a)
		var h_near := 5.5
		var h_far := 17.5 if _weapon_hit_killed else 13.5
		var hw := 3.2 if _weapon_hit_killed else 2.4
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_weapon_reticle.draw_line(c + d * h_near, c + d * h_far, hshadow, hw + 1.6, true)
			_weapon_reticle.draw_line(c + d * h_near, c + d * h_far, hcol, hw, true)


func _setup_telemetry() -> void:
	var safe := _get_hud_safe_insets()
	var safe_l := float(safe["left"])
	var safe_r := float(safe["right"])
	var safe_t := float(safe["top"])
	var safe_b := float(safe["bottom"])
	var left_row := HBoxContainer.new()
	left_row.name = "TelemetryLeftRow"
	left_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_row.add_theme_constant_override("separation", 8)
	left_row.position = Vector2(22 + safe_l, 22 + safe_t)
	_hud.add_child(left_row)
	var left_ico := _make_hud_icon("icon_drone_topdown", Vector2(18, 18), Color(0.91, 0.96, 0.98, 0.92))
	left_ico.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left_row.add_child(left_ico)
	_telem_left = Label.new()
	_telem_left.add_theme_font_size_override("font_size", 16)
	_telem_left.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	_telem_left.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_telem_left.add_theme_constant_override("outline_size", 4)
	left_row.add_child(_telem_left)
	var right_row := HBoxContainer.new()
	right_row.name = "TelemetryRightRow"
	right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_row.alignment = BoxContainer.ALIGNMENT_END
	right_row.add_theme_constant_override("separation", 8)
	right_row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_row.offset_left = -(290.0 + safe_r)
	right_row.offset_top = 22.0 + safe_t
	right_row.offset_right = -(22.0 + safe_r)
	_hud.add_child(right_row)
	_telem_right = Label.new()
	_telem_right.add_theme_font_size_override("font_size", 16)
	_telem_right.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	_telem_right.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_telem_right.add_theme_constant_override("outline_size", 4)
	_telem_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_telem_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_row.add_child(_telem_right)
	var right_ico := _make_hud_icon("icon_battery_pack", Vector2(18, 18), Color(0.22, 0.91, 1.0, 0.92))
	right_ico.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_row.add_child(right_ico)

	# Small field-wind cue in the lower-left corner.  It is hidden in Arcade
	# (wind_sim off) and shows both the relative direction and the gust speed.
	_wind_row = HBoxContainer.new()
	_wind_row.name = "WindIndicatorRow"
	_wind_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wind_row.add_theme_constant_override("separation", 6)
	_wind_row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_wind_row.offset_left = 22.0 + safe_l
	_wind_row.offset_top = -(46.0 + safe_b)
	_wind_row.offset_right = 380.0 + safe_l
	_wind_row.offset_bottom = -(18.0 + safe_b)
	_wind_row.visible = false
	_hud.add_child(_wind_row)
	_wind_row.add_child(_make_hud_icon("icon_wind_sock", Vector2(16, 16), Color(1.0, 0.82, 0.42, 0.95)))
	_wind_indicator = Label.new()
	_wind_indicator.add_theme_font_size_override("font_size", 15)
	_wind_indicator.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42, 0.95))
	_wind_indicator.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_wind_indicator.add_theme_constant_override("outline_size", 3)
	_wind_indicator.visible = true
	_wind_row.add_child(_wind_indicator)


func _on_viewport_size_changed() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	var safe := _get_hud_safe_insets()
	var safe_l := float(safe["left"])
	var safe_r := float(safe["right"])
	var safe_t := float(safe["top"])
	var safe_b := float(safe["bottom"])
	var left_row := _hud.get_node_or_null("TelemetryLeftRow") as Control
	if left_row != null:
		left_row.position = Vector2(22.0 + safe_l, 22.0 + safe_t)
	var badge_row := _hud.get_node_or_null("MissionBadgeRow") as Control
	if badge_row != null:
		badge_row.position = Vector2(22.0 + safe_l, 114.0 + safe_t)
	var right_row := _hud.get_node_or_null("TelemetryRightRow") as Control
	if right_row != null:
		right_row.offset_left = -(290.0 + safe_r)
		right_row.offset_top = 22.0 + safe_t
		right_row.offset_right = -(22.0 + safe_r)
	if _top_banner_stack != null and is_instance_valid(_top_banner_stack):
		_top_banner_stack.offset_left = 180.0 + safe_l
		_top_banner_stack.offset_right = -(180.0 + safe_r)
		_top_banner_stack.offset_top = 10.0 + safe_t
		_top_banner_stack.offset_bottom = 114.0 + safe_t
	if _wind_row != null and is_instance_valid(_wind_row):
		_wind_row.offset_left = 22.0 + safe_l
		_wind_row.offset_top = -(46.0 + safe_b)
		_wind_row.offset_right = 380.0 + safe_l
		_wind_row.offset_bottom = -(18.0 + safe_b)
	if TouchControls != null and TouchControls.has_method("reapply_layout"):
		TouchControls.call("reapply_layout")
	apply_hud_customization()


func _hud_safe_rect(vp: Vector2) -> Vector4:
	var safe := _get_hud_safe_insets()
	var unified := HudLayoutManagerScript.get_safe_insets(vp)
	return Vector4(
		maxf(float(safe.get("left", 0.0)), unified.x),
		maxf(float(safe.get("top", 0.0)), unified.y),
		maxf(float(safe.get("right", 0.0)), unified.z),
		maxf(float(safe.get("bottom", 0.0)), unified.w)
	)


func _hud_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var r := vp.get_visible_rect().size
		if r.x >= 10.0 and r.y >= 10.0:
			return r
	return Vector2(1920.0, 1080.0)


func apply_hud_customization() -> void:
	if _hud == null or not is_instance_valid(_hud) or not is_inside_tree():
		return
	var vp := _hud_viewport_size()
	var safe := _hud_safe_rect(vp)

	var left_row_ctrl := _hud.get_node_or_null("TelemetryLeftRow") as Control
	var badge_row_ctrl := _hud.get_node_or_null("MissionBadgeRow") as Control
	var right_row_ctrl := _hud.get_node_or_null("TelemetryRightRow") as Control
	var items: Array = [
		["fpv_telem_left", left_row_ctrl],
		["fpv_mission", badge_row_ctrl],
		["fpv_telem_right", right_row_ctrl],
		["fpv_top_banner", _top_banner_stack],
		["fpv_wind", _wind_row],
	]
	for entry in items:
		var cid: String = str(entry[0])
		var ctrl := entry[1] as Control
		if ctrl != null and is_instance_valid(ctrl):
			var spec := HudLayoutManagerScript.get_default_osd_spec(cid, vp, safe)
			HudLayoutManagerScript.apply_to_control(
				ctrl, cid,
				spec.get("rect", Rect2(20, 20, 220, 48)) as Rect2,
				vp, safe,
				spec.get("pivot", Vector2.ZERO) as Vector2
			)

	# Guarantee non-overlapping vertical stacking on top-left (TelemetryLeftRow -> MissionBadgeRow)
	if left_row_ctrl != null and is_instance_valid(left_row_ctrl) and left_row_ctrl.visible \
			and badge_row_ctrl != null and is_instance_valid(badge_row_ctrl) and badge_row_ctrl.visible \
			and not HudLayoutManagerScript.has_custom_pos("fpv_mission"):
		var left_h := maxf(left_row_ctrl.size.y, left_row_ctrl.get_combined_minimum_size().y) * left_row_ctrl.scale.y
		var badge_h := maxf(badge_row_ctrl.size.y, badge_row_ctrl.get_combined_minimum_size().y) * badge_row_ctrl.scale.y
		var min_badge_y := left_row_ctrl.position.y + left_h + 10.0
		var max_badge_y := maxf(safe.y + 4.0, vp.y - safe.w - badge_h - 4.0)
		badge_row_ctrl.position.y = clampf(maxf(badge_row_ctrl.position.y, min_badge_y), safe.y + 4.0, max_badge_y)

	var combat_hud := get_node_or_null("CombatHUD")
	if combat_hud != null and combat_hud.has_method("apply_hud_customization"):
		combat_hud.call("apply_hud_customization")

	var drone := get_node_or_null("Drone")
	if drone != null:
		var dhud = drone.get("hud")
		if dhud != null and dhud.has_method("apply_hud_customization"):
			dhud.call("apply_hud_customization")

	# Guarantee non-overlapping vertical stacking on top-right (TelemetryRightRow -> CombatStats / FlightMode)
	if right_row_ctrl != null and is_instance_valid(right_row_ctrl) and right_row_ctrl.visible:
		var right_h := maxf(right_row_ctrl.size.y, right_row_ctrl.get_combined_minimum_size().y) * right_row_ctrl.scale.y
		var right_bottom := right_row_ctrl.position.y + right_h + 10.0
		if combat_hud is CanvasLayer and (combat_hud as CanvasLayer).visible \
				and not HudLayoutManagerScript.has_custom_pos("fpv_combat_stats"):
			var c_tr := combat_hud.get_node_or_null("Root/TopRight") as Control
			if c_tr != null and is_instance_valid(c_tr) and c_tr.visible:
				var c_h := maxf(c_tr.size.y, c_tr.get_combined_minimum_size().y) * c_tr.scale.y
				var max_cy := maxf(safe.y + 4.0, vp.y - safe.w - c_h - 4.0)
				c_tr.position.y = clampf(maxf(c_tr.position.y, right_bottom), safe.y + 4.0, max_cy)
				right_bottom = c_tr.position.y + c_h + 8.0
		if drone != null and not HudLayoutManagerScript.has_custom_pos("fpv_flight_mode"):
			var dhud_r = drone.get("hud")
			if dhud_r is Control and (dhud_r as Control).visible:
				var fm_ctrl := (dhud_r as Control).get_node_or_null("MarginContainer") as Control
				if fm_ctrl != null and is_instance_valid(fm_ctrl) and fm_ctrl.visible:
					var fm_h := maxf(fm_ctrl.size.y, fm_ctrl.get_combined_minimum_size().y) * fm_ctrl.scale.y
					var max_fy := maxf(safe.y + 4.0, vp.y - safe.w - fm_h - 4.0)
					fm_ctrl.position.y = clampf(maxf(fm_ctrl.position.y, right_bottom), safe.y + 4.0, max_fy)

	if _stick_overlay != null and is_instance_valid(_stick_overlay) and _stick_overlay.has_method("apply_hud_customization"):
		_stick_overlay.call("apply_hud_customization")


func _queue_hud_reflow() -> void:
	if _hud_reflow_queued or not is_inside_tree():
		return
	_hud_reflow_queued = true
	call_deferred("_do_hud_reflow")


func _do_hud_reflow() -> void:
	_hud_reflow_queued = false
	if not is_inside_tree():
		return
	apply_hud_customization()
	if TouchControls != null and TouchControls.has_method("reapply_layout") and (TouchControls.get("enabled") == true):
		TouchControls.call("reapply_layout")


func set_hud_edit_preview(active: bool) -> void:
	if _hud_edit_preview == active:
		return
	_hud_edit_preview = active
	if _hud == null or not is_instance_valid(_hud):
		return
	if active:
		_hud_edit_saved_vis.clear()
		_hud_edit_saved_texts.clear()
		if _wind_row != null and is_instance_valid(_wind_row):
			_hud_edit_saved_vis["wind"] = _wind_row.visible
			_wind_row.visible = true
			if _wind_indicator != null and is_instance_valid(_wind_indicator):
				_hud_edit_saved_texts["wind"] = _wind_indicator.text
				if _wind_indicator.text.is_empty():
					_wind_indicator.text = "ВІТЕР: 4 м/с · ПН-ЗХ" if not MenuUI.is_english() else "WIND: 4 m/s · NW"
		if _radio_subtitle_panel != null and is_instance_valid(_radio_subtitle_panel):
			_radio_subtitle_panel.visible = false
		if _hud_message != null and is_instance_valid(_hud_message):
			_hud_edit_saved_vis["msg"] = _hud_message.visible
			_hud_edit_saved_texts["msg"] = _hud_message.text
			if not _hud_message.visible or _hud_message.text.is_empty():
				_hud_message.text = "ПІДКАЗКА / СТАТУС ПОЛЬОТУ" if not MenuUI.is_english() else "FLIGHT STATUS BANNER"
				_hud_message.visible = true
		apply_hud_customization()
	else:
		if _wind_row != null and is_instance_valid(_wind_row) and _hud_edit_saved_vis.has("wind"):
			_wind_row.visible = bool(_hud_edit_saved_vis["wind"])
			if _wind_indicator != null and is_instance_valid(_wind_indicator) and _hud_edit_saved_texts.has("wind"):
				_wind_indicator.text = str(_hud_edit_saved_texts["wind"])
		if _radio_subtitle_panel != null and is_instance_valid(_radio_subtitle_panel) and _hud_edit_saved_vis.has("radio"):
			_radio_subtitle_panel.visible = bool(_hud_edit_saved_vis["radio"])
			if _radio_subtitle != null and is_instance_valid(_radio_subtitle):
				_radio_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
				if _hud_edit_saved_texts.has("radio"):
					_radio_subtitle.text = str(_hud_edit_saved_texts["radio"])
		if _hud_message != null and is_instance_valid(_hud_message) and _hud_edit_saved_vis.has("msg"):
			_hud_message.visible = bool(_hud_edit_saved_vis["msg"])
			if _hud_edit_saved_texts.has("msg"):
				_hud_message.text = str(_hud_edit_saved_texts["msg"])
		_hud_edit_saved_vis.clear()
		_hud_edit_saved_texts.clear()
		apply_hud_customization()


func get_customizable_hud_elements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _hud == null or not is_instance_valid(_hud):
		return out
	var mapping := [
		["fpv_telem_left", _hud.get_node_or_null("TelemetryLeftRow") as Control],
		["fpv_mission", _hud.get_node_or_null("MissionBadgeRow") as Control],
		["fpv_telem_right", _hud.get_node_or_null("TelemetryRightRow") as Control],
		["fpv_top_banner", _top_banner_stack],
		["fpv_wind", _wind_row],
	]
	var combat_hud := get_node_or_null("CombatHUD")
	if combat_hud is CanvasLayer and (combat_hud as CanvasLayer).visible:
		var tr := combat_hud.get_node_or_null("Root/TopRight") as Control
		if tr != null and tr.visible:
			mapping.append(["fpv_combat_stats", tr])
	var drone_node := get_node_or_null("Drone")
	if drone_node != null:
		var dhud := drone_node.get("hud") as Control
		if dhud != null and is_instance_valid(dhud) and dhud.visible:
			var mc := dhud.get_node_or_null("MarginContainer") as Control
			if mc != null and mc.visible and mc.modulate.a > 0.02:
				mapping.append(["fpv_flight_mode", mc])
			var rpm := dhud.get_node_or_null("HUDRPM") as Control
			if rpm != null and rpm.visible and rpm.modulate.a > 0.02:
				mapping.append(["fpv_rpm", rpm])
	var vp := _hud_viewport_size()
	for item in mapping:
		var cid: String = item[0]
		var ctrl := item[1] as Control
		if ctrl == null or not is_instance_valid(ctrl) or not ctrl.visible:
			continue
		var eff_s := HudLayoutManagerScript.get_effective_scale(cid)
		# Editor hit-testing works in viewport coordinates: a container-managed
		# child's local position is meaningless there, so use the global rect.
		var r := Rect2(ctrl.get_global_rect().position, ctrl.size * eff_s)
		r.size = Vector2(
			clampf(r.size.x, 80.0, vp.x * 0.82),
			clampf(r.size.y, 28.0, vp.y * 0.28)
		)
		out.append({"id": cid, "control": ctrl, "rect": r})
	return out


func _is_perf_debug_overlay_enabled() -> bool:
	if OS.has_environment("SHOW_FPS_OVERLAY") or OS.has_environment("QA_FPS_HUD"):
		return true
	var gfx := get_node_or_null("/root/Graphics")
	return gfx != null and (gfx.get("debug_metrics_overlay") == true)


func _update_telemetry(delta: float) -> void:
	if _telem_left == null:
		return
	var drone := _get_perf_drone()
	if drone == null:
		return
	var armed: bool = drone.flight_controller != null and drone.flight_controller.state_armed
	var throttle := 0.0
	var radio := _get_perf_radio()
	if radio != null:
		var input_arr = radio.get("input")
		if input_arr is Array and input_arr.size() > 0:
			throttle = clampf(input_arr[0], 0.0, 1.0)
	var p := DroneCatalog.preset(Global.drone_preset)
	var cells := maxi(int(drone.battery_cells), 1)
	var v_nom := float(drone.battery_cell_voltage_rest) * float(cells)
	var current := 0.4
	var cell_v := _battery / float(cells)
	if armed:
		# The drone owns the real pack model (LiPo vs Li-ion internal
		# resistance, burst current, sustained heat soak).
		current = float(drone.battery_current_draw)
		if current <= 0.05:
			var base_a := 1.4
			var max_a := float(p.get("battery_max_current", 75.0))
			current = base_a + throttle * throttle * maxf(max_a - base_a, 12.0)
		_battery = float(drone.battery_voltage)
		if _battery <= 0.01:
			_battery = clampf(v_nom - current * 0.025, v_nom * 0.75, v_nom)
		cell_v = float(drone.battery_cell_voltage)
		if cell_v <= 0.01:
			cell_v = _battery / float(cells)
	else:
		# Ground idle: avionics draw only, the pack is not under load.
		current = 0.4
		var rest_v := float(drone.battery_voltage) if float(drone.battery_voltage) > 0.1 else v_nom
		_battery = lerpf(_battery, rest_v, minf(1.0, delta * 3.0))
		cell_v = _battery / float(cells)
	_mah += current * delta / 3.6
	# Pack integration stays per-frame; every readout below is recomputed and
	# shaped at ~16.7 Hz to keep text shaping off the per-frame budget.
	_telemetry_tick -= delta
	_telemetry_accum += delta
	if _telemetry_tick > 0.0:
		return
	delta = _telemetry_accum
	_telemetry_accum = 0.0
	_telemetry_tick = 0.060

	var speed_kmh := drone.linear_velocity.length() * 3.6
	var altitude := drone.global_position.y - _ground_y
	var mode_str := "ACRO"
	if drone.flight_controller != null:
		mode_str = FlightController.mode_name(drone.flight_controller.flight_mode)
	var is_combat: bool = bool(p.get("combat", false))
	var has_drop: bool = bool(p.get("has_drop", false))
	var is_dual := has_drop and bool(p.get("kamikaze", false))
	var ammo_line := ""
	if Global.play_mode == Global.PlayMode.COMBAT and is_combat:
		if is_dual:
			if MenuUI.is_mobile_ui():
				ammo_line = _txt("СКИД / БЧ (%d) · НА ЕКРАНІ\n", "DROP / WH (%d) · ON SCREEN\n") % _ammo_count()
			else:
				ammo_line = _txt("СКИД [G] / БЧ [F] · %d\n", "DROP [G] / WH [F] · %d\n") % _ammo_count()
		elif has_drop:
			ammo_line = _txt("СКИД %d  [G]\n", "DROP %d  [G]\n") % _ammo_count()
		elif MenuUI.is_mobile_ui():
			ammo_line = _txt("БЧ  · КНОПКА НА ЕКРАНІ\n", "WARHEAD · SCREEN BUTTON\n")
		else:
			ammo_line = _txt("БЧ 1x  [F]\n", "WARHEAD 1x  [F]\n")
	if _has_mounted_weapon():
		ammo_line = ""
	_scene_uptime += delta
	if _scene_uptime > 0.6:
		# Engine FPS is already smoothed over real frames; deriving it from the
		# accumulated OSD delta would always read 12 FPS.
		_fps_ema = lerpf(_fps_ema, float(Engine.get_frames_per_second()), 0.35)
	var fps_val := int(round(_fps_ema))
	var batt_tag := ""
	var low_voltage := cell_v < 3.5
	if low_voltage:
		batt_tag = _txt("  НИЗЬКА НАПРУГА!", "  LOW VOLTAGE!")
	var is_freestyle := frontline_map == "uman" \
			or (Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training)
	var fiber_mode: bool = Global != null and not is_freestyle \
			and bool(Global.menu_settings.get("fiber_optic_mode", false))
	if fiber_mode and not _fiber_snapped and _reb != null:
		_reb.in_ew = 0.0
		_reb.link_quality = 1.0
		_reb.failsafe = false
	var jamming: bool = (not fiber_mode) and _reb != null and _reb.in_ew > 0.08
	var warn_phase := int(Time.get_ticks_msec() / 280) % 2 == 0
	var lq_line := ""
	if fiber_mode:
		if _fiber_snapped:
			lq_line = "\n%s: %s" % [_txt("ОПТО", "FIBER"), _txt("ОБРИВ [FAILSAFE]", "SNAPPED [FAILSAFE]")]
		else:
			var rem_m := maxi(0, int(round(FIBER_SPOOL_LIMIT_M - _fiber_spool_used_m)))
			var low_tag := _txt("МАЛО КАБЕЛЮ!", "LOW SPOOL!") if (rem_m <= 250 and warn_phase) \
					else _txt("БЕЗ РЕБ", "EW IMMUNE")
			lq_line = "\n%s: %d / %d %s [%s]" % [
				_txt("ОПТО ЗАЛ.", "FIBER REM."),
				rem_m,
				int(FIBER_SPOOL_LIMIT_M),
				_txt("м", "m"),
				low_tag
			]
	elif _reb != null:
		var jam_tag := ""
		if jamming:
			jam_tag = _txt("  ПРИДУШЕННЯ", "  JAMMED") if warn_phase else ""
		if _reb.mobile_ew_active and jamming:
			jam_tag = _txt("  РЕБ", "  EW")
		var link_status := _reb.get_status_text()
		# The REB subsystem keeps English tokens for QA; the HUD speaks
		# Ukrainian, so translate only the displayed copy.
		if not MenuUI.is_english():
			match link_status:
				"UNLIMITED":
					link_status = "БЕЗ ОБМЕЖЕНЬ"
				"FAILSAFE":
					link_status = "ФЕЙЛСЕЙФ"
				"CRITICAL":
					link_status = "КРИТИЧНО"
				"WEAK":
					link_status = "СЛАБКИЙ"
				"OK":
					link_status = "НОРМА"
				"LINK":
					link_status = "ЗВ'ЯЗОК"
		lq_line = "\nLQ %d%%  %s%s  |  %.0f ms" % [
				_reb.get_lq_percent(), link_status, jam_tag, _reb.latency_ms]
	var q_lvl := QualityManagerScript.get_active_level()
	var q_short := _txt("НИЗ", "LOW")
	if q_lvl == 1:
		q_short = _txt("СЕР", "MED")
	elif q_lvl == 2:
		q_short = _txt("ВИС", "HIGH")
	elif q_lvl == 3:
		q_short = "ULTRA"
	# Low-voltage beeper: classic double beep, faster when the pack is critical.
	if low_voltage and _beeper_player != null:
		_beeper_timer -= delta
		if _beeper_timer <= 0.0:
			_beeper_timer = 0.55 if cell_v < 3.35 else 1.15
			_beeper_player.volume_db = -8.0 if cell_v < 3.35 else -14.0
			_beeper_player.play()
	else:
		_beeper_timer = 0.0
	if low_voltage and not _low_battery_announced:
		_low_battery_announced = true
		_set_flash("НИЗЬКА НАПРУГА БАТАРЕЇ — ПРИЗЕМЛЮЙТЕСЬ" if not MenuUI.is_english()
				else "LOW BATTERY — LAND NOW")
		_play_radio_callout(_txt("БАТАРЕЯ КРИТИЧНА — ПОВЕРТАЙСЯ НА БАЗУ",
				"BATTERY CRITICAL — RETURN TO BASE"), true)
	elif not low_voltage:
		_low_battery_announced = false
	if jamming != _ew_was_active:
		_ew_was_active = jamming
		_play_alert("ew_enter" if jamming else "ew_exit", -7.0)
		if jamming:
			Haptics.pulse(80, 0.35, "ew")
			_play_radio_callout(_txt("РЕБ! ГЛУШІННЯ — ВТРАТА ЗВ'ЯЗКУ",
				"EW JAMMING — CONTROL LINK DEGRADED"), true)
	if jamming and not _jamming_announced:
		_jamming_announced = true
		_set_flash("РЕБ: ГЛУШІННЯ · JAMMING" if not MenuUI.is_english()
				else "EW: JAMMING")
	elif not jamming:
		_jamming_announced = false
	var critical_lq: bool = (_reb != null and _reb.limits_enabled \
			and _reb.link_quality < 0.20) or (_reb != null and _reb.fiber_snapped)
	if critical_lq and not _lq_was_critical:
		_play_alert("lq_critical", -8.0)
		_lq_warn_timer = 3.0
	_lq_was_critical = critical_lq
	if critical_lq:
		_lq_warn_timer -= delta
		if _lq_warn_timer <= 0.0:
			_lq_warn_timer = 3.0
			_play_alert("lq_critical", -10.0)
	else:
		_lq_warn_timer = 0.0

	_update_wind_indicator()
	_update_threat_indicator()
	var weapon_tag := ""
	if _weapon_controller != null and is_instance_valid(_weapon_controller) \
			and _weapon_controller.get_weapon_id() != "none":
		weapon_tag = "  |  " + _weapon_controller.get_ammo_text(MenuUI.is_english())
	var next_left := "%s\n%s%s   GAS %d%%%s%s" % [
			_txt("ДВИГУНИ УВІМКНЕНО" if armed else "ДВИГУНИ ВИМКНЕНО",
				"MOTORS ARMED" if armed else "MOTORS DISARMED"),
			ammo_line, mode_str, int(throttle * 100.0), weapon_tag, _prop_hud_status()]
	if next_left != _last_telem_left_text:
		_last_telem_left_text = next_left
		_telem_left.text = next_left
		var left_lines := next_left.count("\n") + 1
		if left_lines != _last_telem_left_lines:
			_last_telem_left_lines = left_lines
			_queue_hud_reflow()
	var fiber_warn := fiber_mode and (_fiber_snapped or (FIBER_SPOOL_LIMIT_M - _fiber_spool_used_m) <= 250.0)
	var warning := low_voltage or jamming or fiber_warn \
			or (_reb != null and (_reb.failsafe or _reb.link_quality < 0.32))
	var warn_state := (2 if warn_phase else 1) if warning else 0
	if warn_state != _last_telem_warn_state:
		_last_telem_warn_state = warn_state
		if warn_state == 0:
			_telem_right.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
		else:
			var warn_color := Color(1.0, 0.22, 0.18, 0.98) if warn_state == 2 \
					else Color(0.55, 0.04, 0.03, 0.95)
			_telem_right.add_theme_color_override("font_color", warn_color)
	var next_right := "%d FPS  [%s]\n%.2f V  |  %.1f V%s\n%d mAh  |  %.1f A%s\n%.0f km/h   %.0f m" % [
			fps_val, q_short, cell_v, _battery, batt_tag, int(_mah), current, lq_line,
			speed_kmh, altitude]
	if _is_perf_debug_overlay_enabled():
		var fps_live := maxf(1.0, float(Engine.get_frames_per_second()))
		var st_ms := clampf(1000.0 / fps_live, 0.1, 250.0)
		var dc_cnt := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
		var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var vp_dbg := get_viewport()
		var s3d := vp_dbg.scaling_3d_scale if vp_dbg != null else 1.0
		var eco_tag := "ECO" if QualityManagerScript.is_eco_mode() else "STD"
		next_right = "%d FPS (%.1f ms) · %d DC · %.0f MB [%s]\n%.2f V  |  %.1f V%s\n%d mAh  |  %.1f A%s\n%.0f km/h   %.0f m" % [
			int(round(fps_live)), st_ms, dc_cnt, vram_mb, q_short,
			cell_v, _battery, batt_tag, int(_mah), current, lq_line, speed_kmh, altitude]
		if _perf_debug_panel != null and is_instance_valid(_perf_debug_panel):
			_perf_debug_panel.visible = true
			var dbg_line := "%d FPS (%.1fms) | DC %d | TRIS %dk | VRAM %.0fMB | RAM %.0fMB | ORPHAN %d | %s/%s s=%.2f" % [
				int(round(fps_live)), st_ms, dc_cnt, prims / 1000, vram_mb, mem_mb, orphans, q_short, eco_tag, s3d
			]
			if _perf_debug_label != null and dbg_line != _last_perf_debug_text:
				_last_perf_debug_text = dbg_line
				_perf_debug_label.text = dbg_line
	elif _perf_debug_panel != null and is_instance_valid(_perf_debug_panel):
		_perf_debug_panel.visible = false
	if next_right != _last_telem_right_text:
		_last_telem_right_text = next_right
		_telem_right.text = next_right
		var right_lines := next_right.count("\n") + 1
		if right_lines != _last_telem_right_lines:
			_last_telem_right_lines = right_lines
			_queue_hud_reflow()


func _update_wind_indicator() -> void:
	if _wind_indicator == null:
		return
	var show_wind := bool(GameSettings.hud_config.get("wind_sim", false))
	if _wind_row != null:
		_wind_row.visible = show_wind
	if not show_wind:
		_wind_indicator.visible = false
		return
	var wind := Vector3(_current_wind_vector.x, 0.0, _current_wind_vector.z)
	var speed := wind.length()
	_wind_indicator.visible = true
	if speed < 0.15:
		_wind_indicator.text = _txt("ВІТЕР  ·  ШТИЛЬ", "WIND  ·  CALM")
		_wind_indicator.add_theme_color_override("font_color", Color(0.75, 0.82, 0.78, 0.9))
		return
	var arrow := _arrow_from_direction(wind)
	var gust := speed >= 7.0
	_wind_indicator.text = "%s  %s  %.1f %s%s" % [
			_txt("ВІТЕР", "WIND"), arrow, speed, _txt("м/с", "m/s"),
			_txt("  ПОРИВ", "  GUST") if gust else ""]
	_wind_indicator.add_theme_color_override("font_color",
			Color(1.0, 0.55, 0.25, 0.98) if gust else Color(1.0, 0.82, 0.42, 0.95))


## Arrow in screen space for a world-space direction: ↑ means "ahead of the
## current view", → means "to the right", ↓ means "behind".
func _arrow_from_direction(world_dir: Vector3) -> String:
	var direction := Vector3(world_dir.x, 0.0, world_dir.z)
	if direction.length() < 0.01:
		return "·"
	direction = direction.normalized()
	var fwd := Vector3.FORWARD
	var right := Vector3.RIGHT
	if camera != null:
		fwd = -camera.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length() > 0.01:
			fwd = fwd.normalized()
		else:
			fwd = Vector3.FORWARD
		right = camera.global_transform.basis.x
		right.y = 0.0
		if right.length() > 0.01:
			right = right.normalized()
		else:
			right = Vector3.RIGHT
	var bearing := atan2(direction.dot(right), direction.dot(fwd))
	var arrow_idx := int(round(bearing / (PI / 4.0))) % 8
	if arrow_idx < 0:
		arrow_idx += 8
	var arrows := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
	return arrows[arrow_idx]


func _update_threats(delta: float) -> void:
	_threat_timer = maxf(_threat_timer - delta, 0.0)
	_sam_warn_timer -= delta
	_kamikaze_warn_timer -= delta
	_threat_scan_tick -= delta
	if _threat_scan_tick > 0.0:
		return
	_threat_scan_tick = 0.2
	var drone := _get_perf_drone()
	if drone == null:
		return
	var nearest_sam: Vehicle = null
	var sam_dist_sq := 202500.0
	var nearest_shahed: Vehicle = null
	var shahed_dist_sq := 129600.0
	for node in get_tree().get_nodes_in_group("combat_target"):
		if not is_instance_valid(node) or not (node is Vehicle):
			continue
		var vehicle := node as Vehicle
		if vehicle.is_destroyed or not vehicle.hostile:
			continue
		var d_sq := drone.global_position.distance_squared_to(vehicle.global_position)
		if vehicle.kind == Vehicle.Kind.SAM and d_sq < sam_dist_sq:
			sam_dist_sq = d_sq
			nearest_sam = vehicle
		elif vehicle.kind == Vehicle.Kind.SHAHED and d_sq < shahed_dist_sq:
			shahed_dist_sq = d_sq
			nearest_shahed = vehicle
	if nearest_sam != null:
		var sam_dist := sqrt(sam_dist_sq)
		_threat_position = nearest_sam.global_position
		_threat_kind = "ЗРК"
		_threat_timer = maxf(_threat_timer, 0.45)
		if _sam_warn_timer <= 0.0:
			_sam_warn_timer = lerpf(1.25, 0.35,
					clampf(1.0 - sam_dist / 450.0, 0.0, 1.0))
			CombatSfxScript.play_alert_3d(self, nearest_sam.global_position,
					"sam_lock", -13.0, 24.0, 520.0)
	elif nearest_shahed != null:
		_threat_position = nearest_shahed.global_position
		_threat_kind = "БПЛА"
		_threat_timer = maxf(_threat_timer, 0.45)
		if _kamikaze_warn_timer <= 0.0:
			_kamikaze_warn_timer = 0.85
			CombatSfxScript.play_alert_3d(self, nearest_shahed.global_position,
					"kamikaze", -12.0, 18.0, 420.0)
	_scan_fpv_kamikaze_threat(drone)


## Enemy FPV kamikazes (EnemyKamikazeDrone) take warning priority: they close
## at ~25-29 m/s so the pilot gets a pulsing tone that speeds up as they near.
func _scan_fpv_kamikaze_threat(drone: Node3D) -> void:
	var nearest: Node3D = null
	var best_sq := 170.0 * 170.0
	for node in get_tree().get_nodes_in_group("enemy_kamikaze"):
		if not is_instance_valid(node) or not (node is EnemyKamikazeDrone):
			continue
		var kz := node as EnemyKamikazeDrone
		if not kz.hostile or kz.phase == EnemyKamikazeDrone.Phase.FALLING \
				or kz.phase == EnemyKamikazeDrone.Phase.DEAD \
				or kz.phase == EnemyKamikazeDrone.Phase.SPAWN:
			continue
		var d_sq := drone.global_position.distance_squared_to(kz.global_position)
		if d_sq < best_sq:
			best_sq = d_sq
			nearest = kz
	if nearest == null:
		return
	var fpv_dist := sqrt(best_sq)
	_threat_position = nearest.global_position
	_threat_kind = ("FPV %dm" if _is_en() else "FPV %dм") % int(round(fpv_dist))
	_threat_timer = maxf(_threat_timer, 0.45)
	if _kamikaze_warn_timer <= 0.0:
		_kamikaze_warn_timer = lerpf(0.9, 0.22, clampf(1.0 - fpv_dist / 170.0, 0.0, 1.0))
		CombatSfxScript.play_alert_3d(self, nearest.global_position,
				"kamikaze", -9.0, 20.0, 420.0)


func _update_threat_indicator() -> void:
	if _threat_indicator == null:
		return
	var drone := _get_perf_drone()
	if drone == null or _threat_timer <= 0.0 or _threat_position == Vector3.ZERO:
		_threat_indicator.visible = false
		return
	var arrow := _arrow_from_direction(_threat_position - drone.global_position)
	_threat_indicator.text = "⚠ %s  %s" % [_threat_kind, arrow]
	_threat_indicator.add_theme_color_override("font_color",
			Color(1.0, 0.22, 0.18, 0.98) if _threat_kind == "ВОГОНЬ"
			else Color(1.0, 0.55, 0.25, 0.98))
	_threat_indicator.visible = true


## Called by the tracer / combat glue when an enemy round hits the drone.
func report_incoming_fire(source_position: Vector3, kind: String = "ВОГОНЬ") -> void:
	if source_position == Vector3.ZERO:
		return
	_threat_position = source_position
	_threat_kind = kind
	_threat_timer = maxf(_threat_timer, 1.8)


func _setup_drone_weapon() -> void:
	var weapon_drone := get_node_or_null("Drone") as Node3D
	if weapon_drone == null:
		return
	if _weapon_controller != null and is_instance_valid(_weapon_controller):
		if _weapon_controller.get_parent() != null:
			_weapon_controller.get_parent().remove_child(_weapon_controller)
		_weapon_controller.queue_free()
	_weapon_controller = DroneWeaponControllerScript.new()
	_weapon_controller.name = "DroneWeaponController"
	add_child(_weapon_controller)
	_weapon_controller.setup(weapon_drone, self)
	if _has_mounted_weapon():
		_payload_enabled = false
		if _fpv_payload != null and is_instance_valid(_fpv_payload):
			_fpv_payload.visible = false
		_fpv_payload = null
	_refresh_model_visibility()
	if TouchControls != null:
		TouchControls.call("_sync_payload_buttons")


func _ammo_count() -> int:
	if _has_mounted_weapon() and _weapon_controller != null and is_instance_valid(_weapon_controller):
		return int(_weapon_controller.get("_ammo")) if _weapon_controller.get("_ammo") != null else 0
	if _heavy_bomber:
		return _bomb_nodes.size()
	var p := DroneCatalog.preset(Global.drone_preset)
	var has_drop := bool(p.get("has_drop", false))
	if has_drop:
		if Global.play_mode == Global.PlayMode.COMBAT:
			var combat := get_node_or_null("CombatSystem")
			if combat != null and combat.get("ammo") != null:
				return (int(combat.get("ammo")) if combat.get("ammo") != null else 0)
		return _payload_ammo_left
	var combat_ammo := get_node_or_null("CombatSystem")
	if combat_ammo != null and combat_ammo.get("ammo") != null:
		return (int(combat_ammo.get("ammo")) if combat_ammo.get("ammo") != null else 0)
	return 0


func _setup_fpv_camera_for_preset() -> void:
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam == null:
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	_base_fpv_fov = clampf(float(p.get("fpv_fov", 110.0)), 80.0, 120.0)
	cam.cull_mask = 1
	cam.fov = _base_fpv_fov
	cam.near = clampf(float(p.get("fpv_cam_near", 0.015)), 0.015, 0.025)
	cam.far = 2500.0
	var cam_pos: Vector3 = p.get("fpv_cam_pos", Vector3(0.0, 0.056, -0.044))
	if bool(p.get("fpv_quad_ufds", false)):
		cam_pos.y += 0.012
	cam.position = cam_pos
	# Anti-clip reads this as the camera's home offset; keep it authoritative
	# even when the lens is currently pulled back from nearby geometry.
	cam.set_meta("desired_local_pos", cam.position)
	cam.set_meta("base_pos", cam.position)
	# UFDS camera tilt (clamped [-15, 45] deg).
	var pitch := GameSettings.get_camera_tilt(Global.drone_preset) if GameSettings != null \
			else clampf(float(p.get("fpv_cam_pitch", 14.0)), GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT)
	cam.rotation_degrees = Vector3(pitch, 0.0, 0.0)
	cam.set_meta("base_rot", cam.rotation_degrees)


func _ensure_fiber_cable() -> void:
	if _fiber_cable != null and is_instance_valid(_fiber_cable):
		return
	_fiber_cable = MeshInstance3D.new()
	_fiber_cable.name = "FiberOpticCable"
	_fiber_cable.top_level = true
	_fiber_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fiber_cable_mesh = ImmediateMesh.new()
	_fiber_cable.mesh = _fiber_cable_mesh
	add_child(_fiber_cable)
	_fiber_cable.global_transform = Transform3D.IDENTITY
	_fiber_cable.visible = false
	_fiber_core_mat = _fiber_cable_material(true)
	_fiber_glow_mat = _fiber_cable_material(false)

	_fiber_spool_marker = Node3D.new()
	_fiber_spool_marker.name = "FiberSpool"
	_fiber_spool_marker.top_level = true
	add_child(_fiber_spool_marker)
	var drum := MeshInstance3D.new()
	var drum_mesh := CylinderMesh.new()
	drum_mesh.top_radius = 0.16
	drum_mesh.bottom_radius = 0.16
	drum_mesh.height = 0.11
	drum.mesh = drum_mesh
	drum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drum_mat := StandardMaterial3D.new()
	drum_mat.albedo_color = Color(0.045, 0.085, 0.075, 1.0)
	drum_mat.metallic = 0.45
	drum_mat.roughness = 0.55
	drum.material_override = drum_mat
	drum.position.y = 0.055
	_fiber_spool_marker.add_child(drum)
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.17
	ring_mesh.outer_radius = 0.235
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	ring.mesh = ring_mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = FIBER_CABLE_COLOR
	ring_mat.emission_enabled = true
	ring_mat.emission = FIBER_CABLE_COLOR
	ring_mat.emission_energy_multiplier = 2.2
	ring.material_override = ring_mat
	ring.position.y = 0.085
	_fiber_spool_marker.add_child(ring)
	_fiber_spool_marker.visible = false


func _fiber_cable_material(core: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(FIBER_CABLE_COLOR.r, FIBER_CABLE_COLOR.g,
			FIBER_CABLE_COLOR.b, 0.96 if core else 0.16)
	mat.emission_enabled = true
	mat.emission = FIBER_CABLE_COLOR
	mat.emission_energy_multiplier = 3.4 if core else 1.2
	mat.render_priority = 2 if core else 1
	return mat


func _fiber_cable_path(anchor: Vector3, tip: Vector3) -> PackedVector3Array:
	_fiber_pts_buf.clear()
	var use_trail := _fiber_trail_pts.size() >= 2 and anchor.distance_squared_to(_fiber_anchor) < 0.25
	if use_trail:
		_fiber_pts_buf.append(anchor)
		for i in range(1, _fiber_trail_pts.size()):
			_fiber_pts_buf.append(_fiber_trail_pts[i])
		var tail_start := _fiber_pts_buf[_fiber_pts_buf.size() - 1]
		var tail_segs := maxi(8, FIBER_CABLE_SEGMENTS + 2 - _fiber_pts_buf.size())
		var seg_horiz := Vector2(tip.x - tail_start.x, tip.z - tail_start.z).length()
		var seg_sag := minf(seg_horiz * 0.025, 1.4)
		for j in range(1, tail_segs + 1):
			var t := float(j) / float(tail_segs)
			var p := tail_start.lerp(tip, t)
			p.y -= seg_sag * 4.0 * t * (1.0 - t)
			p.y = maxf(p.y, anchor.y + 0.018)
			_fiber_pts_buf.append(p)
		_fiber_pts_buf[0] = anchor
		_fiber_pts_buf[_fiber_pts_buf.size() - 1] = tip
		return _fiber_pts_buf
	var horizontal := Vector2(tip.x - anchor.x, tip.z - anchor.z).length()
	var height := maxf(tip.y - anchor.y, 0.0)
	var sag := minf(horizontal * 0.012, 0.32 + height * 0.055)
	sag = minf(sag, 2.6)
	for i in range(FIBER_CABLE_SEGMENTS + 1):
		var t := float(i) / float(FIBER_CABLE_SEGMENTS)
		var p := anchor.lerp(tip, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		# A cable cannot sink through the launch apron even while slack.
		if i > 0:
			p.y = maxf(p.y, anchor.y + 0.018)
		_fiber_pts_buf.append(p)
	_fiber_pts_buf[_fiber_pts_buf.size() - 1] = tip
	return _fiber_pts_buf


func _fiber_ribbon_vertices(points: PackedVector3Array, cam_pos: Vector3,
		core: bool) -> PackedVector3Array:
	_fiber_verts_buf.clear()
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var dir := b - a
		if dir.length_squared() < 0.000001:
			continue
		dir = dir.normalized()
		var mid := (a + b) * 0.5
		var to_cam := cam_pos - mid
		if to_cam.length_squared() < 0.000001:
			to_cam = Vector3.UP
		var side := dir.cross(to_cam.normalized())
		if side.length_squared() < 0.000001:
			side = Vector3.RIGHT
		var cam_dist := mid.distance_to(cam_pos)
		# Perspective-correct screen width: the strand stays legible hundreds of
		# metres out without becoming a pipe as the drone passes the camera.
		var half := 0.022 + minf(cam_dist * 0.0012, 0.18)
		if not core:
			half = 0.060 + minf(cam_dist * 0.0034, 0.46)
		side = side.normalized() * half
		_fiber_verts_buf.append(a - side)
		_fiber_verts_buf.append(a + side)
		_fiber_verts_buf.append(b + side)
		_fiber_verts_buf.append(a - side)
		_fiber_verts_buf.append(b + side)
		_fiber_verts_buf.append(b - side)
	return _fiber_verts_buf


func _rebuild_fiber_cable(tip: Vector3, cam_pos: Vector3) -> void:
	_ensure_fiber_cable()
	if _fiber_cable_mesh == null:
		return
	var pts := _fiber_cable_path(_fiber_anchor, tip)
	_fiber_cable_mesh.clear_surfaces()
	for core in [false, true]:
		var verts := _fiber_ribbon_vertices(pts, cam_pos, core)
		if verts.is_empty():
			continue
		_fiber_cable_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,
				_fiber_core_mat if core else _fiber_glow_mat)
		for v in verts:
			_fiber_cable_mesh.surface_add_vertex(v)
		_fiber_cable_mesh.surface_end()
	_fiber_cable.visible = true
	if _fiber_spool_marker != null:
		_fiber_spool_marker.global_position = _fiber_anchor
		_fiber_spool_marker.visible = true


func _fiber_tail_tip(drone: Node3D) -> Vector3:
	var p := DroneCatalog.preset(Global.drone_preset)
	var cam_off: Vector3 = p.get("fpv_cam_pos", Vector3.ZERO)
	var tail_z := clampf(absf(cam_off.z) + 0.28, 0.28, 0.46)
	return drone.global_position + drone.global_transform.basis.z * tail_z


func _snap_fiber_cable(reason: String) -> void:
	if _fiber_snapped:
		return
	_fiber_snapped = true
	if _fiber_cable != null and is_instance_valid(_fiber_cable):
		_fiber_cable.visible = false
	if _reb != null and _reb.has_method("trigger_fiber_snap"):
		_reb.call("trigger_fiber_snap", reason)
	_play_alert("lq_critical", -4.0)
	if reason == "spool":
		_set_flash(_txt("КОТУШКА ВИЧЕРПАНА (2500 м) — ОБРИВ ОПТОВОЛОКНА!",
				"FIBER SPOOL EXHAUSTED (2500 m) — CABLE SNAPPED!"))
		_play_radio_callout(_txt("Оптоволокно закінчилось, обрив каналу!",
				"Fiber spool exhausted, link lost!"), true)
	else:
		_set_flash(_txt("ОБРИВ ОПТОВОЛОКНА — ВТРАТА ВІДЕО!",
				"FIBER OPTIC SNAPPED — VIDEO LOST!"))


func _update_fiber_cable(drone: Node3D, cam: Camera3D, fiber_mode: bool) -> void:
	if drone == null or not is_instance_valid(drone):
		return
	if not fiber_mode or _fiber_snapped:
		if _fiber_cable != null and is_instance_valid(_fiber_cable):
			_fiber_cable.visible = false
		if _fiber_spool_marker != null and is_instance_valid(_fiber_spool_marker):
			_fiber_spool_marker.visible = _fiber_snapped and _fiber_anchor_ready
		return
	if not _fiber_anchor_ready:
		var behind := drone.global_transform.basis.z
		behind.y = 0.0
		if behind.length_squared() < 0.0001:
			behind = Vector3.BACK
		behind = behind.normalized() * 2.4
		var anchor := drone.global_position + behind
		var ty := _terrain_y(anchor.x, anchor.z)
		if absf(drone.global_position.y - ty) <= 4.5:
			anchor.y = ty + 0.16
		else:
			var space := get_world_3d().direct_space_state if get_world_3d() != null else null
			var placed := false
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(
						anchor + Vector3.UP * 1.2, anchor + Vector3.DOWN * 3.5)
				q.collision_mask = 1
				q.collide_with_areas = false
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					anchor.y = (hit["position"] as Vector3).y + 0.16
					placed = true
			if not placed:
				anchor.y = drone.global_position.y - 0.08
		_fiber_anchor = anchor
		_fiber_anchor_ready = true
		_fiber_trail_pts = PackedVector3Array([_fiber_anchor])
	var tip := _fiber_tail_tip(drone)
	if _fiber_trail_pts.is_empty():
		_fiber_trail_pts.append(_fiber_anchor)
	var last_pt := _fiber_trail_pts[_fiber_trail_pts.size() - 1]
	if tip.distance_to(last_pt) >= 10.0:
		var settled := tip
		var gy := _terrain_y(settled.x, settled.z)
		if absf(settled.y - gy) <= 30.0:
			var drop := clampf((settled.y - gy) * 0.55, 0.0, 2.2)
			settled.y = maxf(gy + 0.09, settled.y - drop)
		_fiber_trail_pts.append(settled)
		if _fiber_trail_pts.size() > 60:
			var thinned := PackedVector3Array([_fiber_trail_pts[0]])
			for k in range(1, _fiber_trail_pts.size() - 1, 2):
				thinned.append(_fiber_trail_pts[k])
			thinned.append(_fiber_trail_pts[_fiber_trail_pts.size() - 1])
			_fiber_trail_pts = thinned
	var cam_pos := cam.global_position if cam != null and is_instance_valid(cam) \
			else drone.global_position + Vector3.UP * 0.15
	_fiber_rebuild_accum += get_process_delta_time()
	if _fiber_cable == null or not is_instance_valid(_fiber_cable) or not _fiber_cable.visible \
			or _fiber_rebuild_accum >= 0.04 or tip.distance_squared_to(_fiber_prev_tip) > 0.0025:
		_fiber_rebuild_accum = 0.0
		_rebuild_fiber_cable(tip, cam_pos)


func _reset_fiber_cable() -> void:
	_fiber_anchor_ready = false
	_fiber_anchor = Vector3.ZERO
	_fiber_spool_used_m = 0.0
	_fiber_snapped = false
	_fiber_low_warned = false
	_fiber_has_prev_tip = false
	_fiber_prev_tip = Vector3.ZERO
	_fiber_prev_speed = 0.0
	_fiber_trail_pts.clear()
	if _reb != null and _reb.has_method("reset_fiber_state"):
		_reb.call("reset_fiber_state")
	if _fiber_cable != null and is_instance_valid(_fiber_cable):
		_fiber_cable.visible = false
	if _fiber_spool_marker != null and is_instance_valid(_fiber_spool_marker):
		_fiber_spool_marker.visible = false


func _update_fpv_camera_fx(delta: float) -> void:
	var drone := _get_perf_drone() as Drone
	if drone == null:
		return
	var cam := drone.get_node_or_null("FPVCamera") as Camera3D
	if cam == null:
		return
	var speed := drone.linear_velocity.length()
	var armed: bool = drone.flight_controller != null and drone.flight_controller.state_armed
	var is_freestyle := frontline_map == "uman" \
			or (Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training)
	var fiber_mode: bool = Global != null and not is_freestyle \
			and bool(Global.menu_settings.get("fiber_optic_mode", false))
	_update_fiber_cable(drone, cam, fiber_mode)
	if armed and fiber_mode and not _fiber_snapped:
		var cur_tip := _fiber_tail_tip(drone)
		if _fiber_has_prev_tip:
			var dl := cur_tip.distance_to(_fiber_prev_tip)
			_fiber_spool_used_m = minf(_fiber_spool_used_m + dl, FIBER_SPOOL_LIMIT_M)
		if _reb != null:
			_reb.fiber_remaining_m = maxf(FIBER_SPOOL_LIMIT_M - _fiber_spool_used_m, 0.0)
		_fiber_prev_tip = cur_tip
		_fiber_has_prev_tip = true
		# Subtle physical spool unwinding drag + snag/exhaustion rupture check.
		if speed > 3.0 and delta > 0.0:
			var drag := clampf(speed * 0.0085, 0.0, 0.35)
			drone.linear_velocity *= maxf(0.0, 1.0 - drag * delta)
		if _fiber_spool_used_m >= FIBER_SPOOL_LIMIT_M:
			_snap_fiber_cable("spool")
		elif (_fiber_prev_speed - speed) > 18.0 and drone.get_contact_count() > 0:
			_snap_fiber_cable("impact")
		elif not _fiber_low_warned and (FIBER_SPOOL_LIMIT_M - _fiber_spool_used_m) <= 250.0:
			_fiber_low_warned = true
			_play_alert("ew_enter", -6.0)
			_set_flash(_txt("УВАГА: ЗАЛИШОК ОПТОВОЛОКНА < 250 м",
					"WARNING: FIBER SPOOL < 250 m"))
		_fiber_prev_speed = speed
	elif not fiber_mode or not armed:
		_fiber_has_prev_tip = false
		_fiber_prev_speed = speed
	if not cam.current:
		return
	if armed:
		# Subtle aerodynamic feel: high-G turns / high-speed dives and low-AGL
		# ground-effect propwash transmit light tactile shake to the FPV feed.
		var ang_spd := drone.angular_velocity.length()
		var dyn_trauma := 0.0
		if speed > 22.0 or ang_spd > 5.0:
			dyn_trauma += clampf(maxf((speed - 22.0) * 0.012, (ang_spd - 5.0) * 0.018), 0.0, 0.055)
		var agl := drone.global_position.y - _terrain_y(drone.global_position.x, drone.global_position.z)
		if agl >= 0.05 and agl < 1.8 and speed > 2.0:
			dyn_trauma += (1.0 - agl / 1.8) * 0.025
		if dyn_trauma > 0.001 and cam.has_method("add_trauma"):
			cam.call("add_trauma", dyn_trauma * delta * 6.0)
	if cam.has_method("step_shake"):
		cam.call("step_shake", delta)
	var target_fov := _base_fpv_fov
	if armed and speed > 8.0:
		target_fov += clampf((speed - 8.0) / 30.0 * 11.0, 0.0, 11.0)
	if cam.has_method("get_fov_offset"):
		target_fov += float(cam.call("get_fov_offset"))
	cam.fov = lerpf(cam.fov, clampf(target_fov, 60.0, 132.0), clampf(delta * 8.0, 0.0, 1.0))


func add_camera_trauma(amount: float) -> void:
	var cam := get_node_or_null("Drone/FPVCamera")
	if cam != null and cam.has_method("add_trauma"):
		cam.call("add_trauma", amount)


func _setup_multi_cameras() -> void:
	# First-person only.  External chase/orbit/front cameras were removed from
	# the game, menus, help and controls; the FPV lens is the only camera.
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var fpv := d.get_node_or_null("FPVCamera") as Camera3D
	if fpv == null:
		return
	cameras = [fpv]
	camera_index = 0
	camera = fpv
	fpv.current = true


func _update_orbit_cam() -> void:
	# Retained as a no-op for any legacy QA script; there is no orbit camera.
	pass


func _setup_chase_view() -> void:
	# Legacy QA hook: there is no chase camera anymore; keep the FPV lens.
	var fpv := get_node_or_null("Drone/FPVCamera") as Camera3D
	if fpv != null:
		camera = fpv
		camera_index = 0
		fpv.current = true


func _setup_recon_view() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	for _step in range(18):
		await get_tree().create_timer(0.12).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		if not is_instance_valid(d):
			return
		d.freeze = true
		d.linear_velocity = Vector3.ZERO
		d.angular_velocity = Vector3.ZERO
		if not _vehicles.is_empty() and is_instance_valid(_vehicles[0]):
			var v: Vehicle = _vehicles[0]
			var fwd := -v.global_transform.basis.z
			var side := v.global_transform.basis.x
			if v.kind == Vehicle.Kind.HELI:
				d.global_position = v.global_position + fwd * 14.5 + side * 6.5 + Vector3.UP * 2.2
				d.look_at(v.global_position + Vector3.UP * 0.5, Vector3.UP)
			elif v.kind == Vehicle.Kind.SHAHED:
				d.global_position = v.global_position + fwd * 5.2 + side * 2.6 + Vector3.UP * 1.1
				d.look_at(v.global_position + Vector3.UP * 0.2, Vector3.UP)
			else:
				d.global_position = v.global_position + fwd * 13.5 + side * 5.8 + Vector3.UP * 4.8
				d.look_at(v.global_position + Vector3.UP * 1.4, Vector3.UP)
		elif not _infantry_units.is_empty() and is_instance_valid(_infantry_units[0]):
			var u: Node3D = _infantry_units[0]
			var fwd := -u.global_transform.basis.z
			var side := u.global_transform.basis.x
			d.global_position = u.global_position + fwd * 7.5 + side * 3.2 + Vector3.UP * 3.0
			d.look_at(u.global_position + Vector3.UP * 1.0, Vector3.UP)


func _attach_fpv_rig(reset_ammo: bool = true) -> void:
	# Uses the real 3D drone model (DroneModel GLB in res://Assets/Drones/ua_norm/)
	# instead of procedurally generating cylinders or wires.
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null:
		var old := cam.get_node_or_null("FPVRig")
		if old != null:
			old.name = "FPVRig_Old"
			old.queue_free()
	var drone := get_node_or_null("Drone")
	if drone != null:
		_model_root = drone.get_node_or_null("DroneModel") as Node3D
	_fpv_rig = _model_root
	var p := DroneCatalog.preset(Global.drone_preset)
	_heavy_bomber = bool(p.get("heavy_bomber", false))
	if reset_ammo:
		_payload_ammo_left = int(p.get("payload", 0))
		if bool(p.get("has_drop", false)):
			var cs_sync := get_node_or_null("CombatSystem")
			if cs_sync != null and cs_sync.get("ammo") != null:
				cs_sync.set("ammo", maxi(int(p.get("payload", 0)), 1))
	_fpv_payload = _find_model_payload(_model_root)
	if _fpv_payload != null:
		_payload_rest = _fpv_payload.transform
	if _heavy_bomber and _fpv_payload != null:
		_bomb_nodes.clear()
		for child in _fpv_payload.get_children():
			if child is Node3D and String(child.name).begins_with("Bomb_"):
				_bomb_nodes.append(child as Node3D)
	var is_combat: bool = bool(p.get("combat", false))
	var is_freestyle := Global != null and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training
	_payload_enabled = is_combat and not is_freestyle and DroneCatalog.supports_payload_actions(Global.drone_preset)
	var has_visual_wh := _has_hanging_warhead()
	if not _payload_enabled and not has_visual_wh:
		if _fpv_payload != null:
			_fpv_payload.visible = false
		_fpv_payload = null
	elif _fpv_payload != null:
		_fpv_payload.visible = has_visual_wh

	var builtin_hud := get_node_or_null("Drone/HUD")
	if builtin_hud != null:
		var mode_label := builtin_hud.get_node_or_null("MarginContainer/FlightMode") as CanvasItem
		if mode_label != null:
			mode_label.visible = false
	_rig_visible = bool(GameSettings.hud_config.get("fpv_rig", true)) if GameSettings != null else true
	_apply_fpv_rig()


## Re-binds the live DroneModel, FPV camera lift/pitch, and per-part FPV
## visibility (hiding all propellers/motor bells and airframe clutter).
## Safe to call after respawn, mid-flight settings updates, or DroneCatalog.apply_to_drone().
func _sync_fpv_drone_model(reset_ammo: bool = false, reattach_sensor: bool = false,
		preserve_tilt: bool = false) -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null or not is_instance_valid(d):
		return
	_hide_drone_visuals(d)
	var live_model := d.get_node_or_null("DroneModel") as Node3D
	var model_changed := (_model_root == null or not is_instance_valid(_model_root) or _model_root != live_model)
	_model_root = live_model
	if _model_root != null:
		DroneCatalog.sync_body_collider_to_model(d, _model_root, Global.drone_preset)
	var cam := d.get_node_or_null("FPVCamera") as Camera3D
	var saved_tilt_x := 0.0
	var has_saved_tilt := false
	if cam != null:
		cam.cull_mask = 1
		if preserve_tilt and cam.has_meta("base_rot"):
			saved_tilt_x = (cam.get_meta("base_rot") as Vector3).x
			has_saved_tilt = true
	if model_changed or reset_ammo:
		_attach_fpv_rig(reset_ammo)
	_setup_fpv_camera_for_preset()
	if cam != null and has_saved_tilt:
		var br := cam.get_meta("base_rot") as Vector3
		cam.set_meta("base_rot", Vector3(saved_tilt_x, br.y, br.z))
		cam.rotation_degrees = Vector3(saved_tilt_x, br.y, br.z)
	if reattach_sensor:
		_setup_warhead_sensor()
	_refresh_model_visibility()


func _on_hud_config_rig_updated() -> void:
	if GameSettings != null:
		_rig_visible = bool(GameSettings.hud_config.get("fpv_rig", true))
		_apply_fpv_rig()


func _is_mobile_prewarm_os() -> bool:
	return (OS.get_name() in ["iOS", "Android"]) or OS.has_environment("QA_SIMULATE_IOS")


## Removes the persistent loading card created by MainMenu/HelpScreen once the
## level has built its terrain and is ready to draw.
func _dismiss_global_loading_overlay() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
	if overlay == null:
		# Direct scene launches have no loading card, but Audio may still be
		# muted by a previous prepare_for_map_load(); never leave it that way.
		Audio.finish_map_load(0.0)
		# QA: a directly launched scene has no menu loading card, but the
		# prewarm can still be exercised and timed.
		if OS.has_environment("DRONE_PREWARM_TEST"):
			await _prewarm_scene_rendering()
			if not is_inside_tree() or not is_instance_valid(self):
				return
		_set_load_progress(97.0,
				"ПІДГОТОВКА ОСВІТЛЕННЯ…" if not MenuUI.is_english() else "PREPARING LIGHTING…")
		ReflectionProbeStaggerScript.activate_deferred_post_load(self, tree)
		_set_load_progress(98.0,
				"ФІНАЛІЗАЦІЯ СЦЕНИ…" if not MenuUI.is_english() else "FINALIZING SCENE…")
		return
	# Pay the shader/texture/shadow-cascade upload cost while the loading card
	# is still covering the screen.  Without this the first frame after the
	# player gains control stalls for 0.5-1.1 s when a new material set enters
	# the view.  QA screenshot/benchmark runs keep the old timing.
	var run_prewarm := (DisplayServer.get_name() != "headless" \
			or OS.has_environment("QA_SIMULATE_IOS") \
			or OS.has_environment("DRONE_PREWARM_TEST")) \
			and not OS.has_environment("SHOT_PATH") \
			and not OS.has_environment("DRONE_SCREENSHOT") \
			and not OS.has_environment("DRONE_FPS_BENCH")
	if run_prewarm:
		await _prewarm_scene_rendering()
		if not is_inside_tree() or not is_instance_valid(self):
			return
	var managed_by_loader := is_instance_valid(overlay) and bool(overlay.get_meta("managed_by_async_loader", false))
	if not managed_by_loader:
		# Unmanaged overlays activate probes via deferred post-load activator so
		# cubemap baking never blocks the loading screen on mobile GPUs.
		_set_load_progress(97.0,
				"ПІДГОТОВКА ОСВІТЛЕННЯ…" if not MenuUI.is_english() else "PREPARING LIGHTING…")
		ReflectionProbeStaggerScript.activate_deferred_post_load(self, tree)
	_set_load_progress(98.0,
			"ФІНАЛІЗАЦІЯ СЦЕНИ…" if not MenuUI.is_english() else "FINALIZING SCENE…")
	if managed_by_loader:
		return
	# Defer freeing unmanaged overlays until after OperatorLaunchController & is_level_ready.
	_pending_unmanaged_overlay_dismiss = true


## Compact 3-frame shader & audio warm-up behind the loading card, cached
## per map/quality/weather key for the session so retries & mode switches load near-instantly.
func _prewarm_scene_rendering() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var weather_id := int(GameSettings.hud_config.get("weather", 0)) if GameSettings != null else 0
	var cache_key := "%s|%d|%d" % [_prewarm_map_id(), QualityManagerScript.get_active_level(), weather_id]
	if _session_prewarmed_keys.has(cache_key) and not OS.has_environment("DRONE_PREWARM_TEST"):
		return
	var warm_text := "КОМПІЛЯЦІЯ ШЕЙДЕРІВ…" if not MenuUI.is_english() else "WARMING SHADERS…"
	_set_load_progress(95.0, warm_text)
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not is_instance_valid(drone):
		return
	var sfx_script = load("res://combat/sfx.gd")
	var need_combat_warm := Global.play_mode == Global.PlayMode.COMBAT \
			or Global.combat_training or OS.has_environment("DRONE_PREWARM_TEST")
	if sfx_script != null and not need_combat_warm:
		sfx_script.race_stream("gate")
	# On iOS/Android, Metal PSO prewarm cameras (fov=120, far=3200) + ShaderPrewarmer
	# GPU batches + panoramic sweep frames hang/OOM at 95%. Keep only lightweight CPU
	# audio warm-up here and proceed straight to ReflectionProbeStagger & flight.
	if _is_mobile_prewarm_os():
		if not _session_combat_fx_warmed:
			_session_combat_fx_warmed = true
			ReconKillCamScript.prewarm()
			KamikazeDroneScript.prewarm()
		_session_prewarmed_keys[cache_key] = true
		_set_load_progress(96.5,
				"ПІДГОТОВКА ОСВІТЛЕННЯ…" if not MenuUI.is_english() else "PREPARING LIGHTING…")
		return
	var vp := get_viewport()
	var prev: Camera3D = vp.get_camera_3d() if vp != null else null
	var cam := Camera3D.new()
	cam.name = "PrewarmCamera"
	cam.fov = 120.0
	cam.near = 0.1
	cam.far = 3200.0
	add_child(cam)
	cam.current = true
	var eye := drone.global_position + Vector3(0.0, 18.0, 0.0)
	var worst_ms := 0.0
	var prewarmer_script = load("res://scripts/util/shader_prewarmer.gd")
	if prewarmer_script != null:
		var pw_res: Dictionary = await prewarmer_script.prewarm_budgeted(self, cam, _prewarm_map_id(), 40.0)
		worst_ms = maxf(worst_ms, float(pw_res.get("worst_frame_ms", 0.0)))
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(cam):
		if cam != null and is_instance_valid(cam):
			cam.queue_free()
		return
	if not _session_combat_fx_warmed:
		_session_combat_fx_warmed = true
		ReconKillCamScript.prewarm()
		KamikazeDroneScript.prewarm()
	var sweep_steps := 2
	for i in range(sweep_steps):
		var yaw := TAU * float(i) / float(sweep_steps)
		cam.global_position = eye
		cam.look_at(eye + Vector3(sin(yaw) * 320.0, -58.0, cos(yaw) * 320.0), Vector3.UP)
		_set_load_progress(95.5 + float(i + 1) * 0.5, warm_text)
		var t0 := Time.get_ticks_usec()
		await tree.process_frame
		if not is_inside_tree() or not is_instance_valid(self) \
				or not is_instance_valid(cam):
			if cam != null and is_instance_valid(cam):
				cam.queue_free()
			return
		worst_ms = maxf(worst_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
	_set_load_progress(96.5,
			"ПІДГОТОВКА ОСВІТЛЕННЯ…" if not MenuUI.is_english() else "PREPARING LIGHTING…")
	print("[PREWARM] compact_budgeted_sweep map=%s worst_frame_ms=%.1f" % [_prewarm_map_id(), worst_ms])
	if prev != null and is_instance_valid(prev):
		prev.current = true
	elif is_instance_valid(drone):
		var fallback := drone.find_child("FPVCamera", true, false) as Camera3D
		if fallback != null:
			fallback.current = true
	if is_instance_valid(cam):
		cam.queue_free()
	_session_prewarmed_keys[cache_key] = true


## Identifies which of the five mobile maps this level instance is.
func _prewarm_map_id() -> String:
	var path := String(scene_file_path)
	if path.contains("OilRig"):
		return "oilrig"
	if path.contains("Airport"):
		return "airport"
	if path.contains("Ruins"):
		return "ruins"
	if path.contains("LisLevel"):
		return "lis_forest_freestyle"
	if path.contains("PromzonaPlavni"):
		return "promzona_plavni"
	if not frontline_map.is_empty():
		return frontline_map
	return str(Global.menu_settings.get("selected_map", "valley"))


## Landmark centres for the shader-warmup sweep: the biggest mid-sized meshes
## of the loaded map (hangars, terminal, rig decks, tankers, ruined blocks,
## factory sheds), spread at least 70 m apart, plus the map centre.
func _prewarm_landmark_points(map_id: String) -> Array[Vector3]:
	var found: Array = []
	var stack: Array[Node] = [self]
	var visited := 0
	while not stack.is_empty() and visited < 20000:
		var n: Node = stack.pop_back()
		visited += 1
		if n is Drone or n is CanvasLayer or n is Camera3D:
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.get_aabb()
				var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
				if longest >= 10.0 and longest <= 450.0:
					found.append([box.size.x * box.size.y * box.size.z + longest, box])
		for c in n.get_children():
			stack.append(c)
	found.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
	var points: Array[Vector3] = []
	for entry in found:
		var box: AABB = entry[1]
		var center := box.get_center()
		var top := Vector3(center.x, box.position.y + box.size.y, center.z)
		var too_close := false
		for q in points:
			if Vector2(q.x - top.x, q.z - top.z).length() < 70.0:
				too_close = true
				break
		if too_close:
			continue
		points.append(top)
		if points.size() >= 8:
			break
	var span := minf(MAP_GROUND_SAFE, 400.0) * 0.45
	var base_y := _find_ground_y(0.0, 0.0)
	points.append(Vector3(0.0, base_y, 0.0))
	if map_id == "oilrig" or map_id == "airport" or map_id == "ruins" \
			or map_id == "lis_forest_freestyle" or map_id == "promzona_plavni":
		for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var c2 := (corner as Vector2) * span
			points.append(Vector3(c2.x, _find_ground_y(c2.x, c2.y), c2.y))
	return points


## Draws every landmark of the active map once behind the loading card so the
## first flight over the rig / airfield / ruins / forest / yard never hitches.
## Returns false when the level was freed mid-sweep.
func _prewarm_map_landmarks(cam: Camera3D, tree: SceneTree) -> bool:
	var map_id := _prewarm_map_id()
	var points := _prewarm_landmark_points(map_id)
	var warm_text := "КОМПІЛЯЦІЯ ШЕЙДЕРІВ…" if not MenuUI.is_english() else "WARMING SHADERS…"
	var height := 60.0
	match map_id:
		"oilrig":
			height = 75.0
		"airport":
			height = 55.0
		"ruins":
			height = 62.0
		"lis_forest_freestyle":
			height = 70.0
	for pi in points.size():
		var p: Vector3 = points[pi]
		cam.global_position = p + Vector3(46.0, height, 46.0)
		cam.look_at(p, Vector3.UP)
		_set_load_progress(98.0 + float(pi + 1) / maxf(1.0, float(points.size())), warm_text)
		for _f in range(2):
			await tree.process_frame
			if not is_inside_tree() or not is_instance_valid(self) \
					or not is_instance_valid(cam):
				return false
	return true


## Any airframe with a physical drop gets the wind-corrected CCIP sight.
func _has_bomb_sight() -> bool:
	if _has_mounted_weapon():
		return false
	if _heavy_bomber:
		return true
	return bool(DroneCatalog.preset(Global.drone_preset).get("has_drop", false))


## Per-unit munition mass for the current airframe (total load / rounds).
func _preset_payload_unit_mass() -> float:
	var p := DroneCatalog.preset(Global.drone_preset)
	var units := maxf(1.0, float(p.get("payload", 1)))
	var total := float(p.get("payload_mass", 0.0))
	if total <= 0.0:
		return 0.0
	return total / units


## Exact release state for the current airframe.  The heavy bomber releases
## from its modelled BombBay; every other dropper uses the shared hardpoint.
## BombSight calls this too, so the CCIP pipper and the spawned rigid body
## always start from the same point with the same velocity.
func _bomb_release_state(drone_node: Node3D, _kind: String = "82mm") -> Dictionary:
	var override := Vector3.INF
	if _heavy_bomber and _fpv_payload != null and is_instance_valid(_fpv_payload):
		override = _fpv_payload.global_position
	return BombBallisticsScript.release_state(drone_node, override)


func _setup_bomber_systems() -> void:
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or _hud == null:
		return
	_bomb_kind = "82mm" if _heavy_bomber else BombBallisticsScript.kind_for_mass(_preset_payload_unit_mass())
	if not is_instance_valid(_bomb_sight):
		_bomb_sight = BombSight.new()
		_bomb_sight.level = self
		_hud.add_child(_bomb_sight)
	_bomb_sight.drone = drone
	_bomb_sight.kind = _bomb_kind
	_bomb_sight.visible = true
	_bomb_sight.force_recompute()
	if _model_root != null:
		_bomb_release_arm = _model_root.find_child("Bomb_Release_Arm", true, false) as Node3D


## Creates the stabilised belly camera as a level child (never an airframe
## child) so drone pitch/roll cannot tilt the drop sight.
func _ensure_bomb_drop_camera() -> Camera3D:
	if _bomb_drop_cam != null and is_instance_valid(_bomb_drop_cam):
		return _bomb_drop_cam
	_bomb_drop_cam = Camera3D.new()
	_bomb_drop_cam.name = "BombDropCamera"
	_bomb_drop_cam.cull_mask = 1
	_bomb_drop_cam.near = 0.08
	_bomb_drop_cam.far = 4000.0
	_bomb_drop_cam.fov = 62.0
	_bomb_drop_cam.current = false
	_bomb_drop_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_bomb_drop_cam)
	return _bomb_drop_cam


func _update_bomb_drop_camera() -> void:
	if not _bomb_cam_active:
		return
	var drone := get_node_or_null("Drone") as Drone
	var has_drop := bool(DroneCatalog.preset(Global.drone_preset).get("has_drop", false))
	if drone == null or not is_instance_valid(drone) or not has_drop:
		_deactivate_bomb_drop_camera()
		return
	var cam := _ensure_bomb_drop_camera()
	var d_xf: Transform3D = drone.get_global_transform_interpolated() \
			if drone.has_method("get_global_transform_interpolated") else drone.global_transform
	var pos := d_xf.origin + Vector3(0.0, -0.18, 0.0)
	var terrain_y := _terrain_height_at(pos.x, pos.z)
	pos.y = maxf(pos.y, terrain_y + 0.35)
	var fwd := -d_xf.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	# -Z (camera forward) = straight down; +Y (camera up) = player heading.
	# This keeps the horizon locked while the airframe oscillates.
	cam.global_transform = Transform3D(Basis(right, fwd, Vector3.UP), pos)
	cam.fov = 32.0 if _bomb_cam_zoom >= 2 else 62.0
	if not cam.current:
		cam.current = true
	if _bomb_sight != null and is_instance_valid(_bomb_sight) and not _bomb_sight.bomb_view:
		_bomb_sight.set_bomb_view(true)


func _deactivate_bomb_drop_camera() -> void:
	_bomb_cam_active = false
	if _bomb_drop_cam != null and is_instance_valid(_bomb_drop_cam):
		_bomb_drop_cam.current = false
	var fpv_cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if fpv_cam != null:
		fpv_cam.set_meta("bomb_view_active", false)
		if is_inside_tree():
			fpv_cam.current = true
	if _bomb_sight != null and is_instance_valid(_bomb_sight):
		_bomb_sight.set_bomb_view(false)
	_refresh_model_visibility()


func toggle_bomb_drop_camera() -> void:
	if _has_mounted_weapon():
		_set_flash(_txt("КАМЕРА СКИДУ ВИМКНЕНА З ПІДВІСНОЮ ЗБРОЄЮ",
				"DROP CAMERA DISABLED WITH MOUNTED WEAPON"))
		return
	var has_drop := bool(DroneCatalog.preset(Global.drone_preset).get("has_drop", false))
	if not has_drop:
		_set_flash(_txt("КАМЕРА СКИДУ ДОСТУПНА ЛИШЕ ДЛЯ ДРОНІВ З БОМБАМИ",
				"DROP CAMERA REQUIRES A BOMB-CARRYING DRONE"))
		return
	_bomb_cam_active = not _bomb_cam_active
	var fpv_cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if _bomb_cam_active:
		var cam := _ensure_bomb_drop_camera()
		cam.fov = 32.0 if _bomb_cam_zoom >= 2 else 62.0
		_update_bomb_drop_camera()
		cam.current = true
		if fpv_cam != null:
			fpv_cam.set_meta("bomb_view_active", true)
		if _bomb_sight != null and is_instance_valid(_bomb_sight):
			_bomb_sight.set_bomb_view(true)
		_set_flash(_txt("КАМЕРА СКИДУ: УВІМК · N — ВИМК · Z — ZOOM",
				"DROP CAMERA: ON · N — OFF · Z — ZOOM"))
	else:
		_deactivate_bomb_drop_camera()
		_set_flash(_txt("КАМЕРА СКИДУ: ВИМК", "DROP CAMERA: OFF"))
	if fpv_cam != null:
		fpv_cam.set_meta("bomb_view_active", _bomb_cam_active)
	_refresh_model_visibility()


func toggle_bomb_cam_zoom() -> void:
	var has_drop := bool(DroneCatalog.preset(Global.drone_preset).get("has_drop", false))
	if not _bomb_cam_active and not has_drop:
		return
	_bomb_cam_zoom = 1 if _bomb_cam_zoom >= 2 else 2
	if _bomb_drop_cam != null and is_instance_valid(_bomb_drop_cam):
		_bomb_drop_cam.fov = 32.0 if _bomb_cam_zoom >= 2 else 62.0
	_set_flash(_txt("ZOOM КАМЕРИ СКИДУ: %d×" % _bomb_cam_zoom,
			"DROP CAMERA ZOOM: %d×" % _bomb_cam_zoom))


func is_bomb_drop_camera_active() -> bool:
	return _bomb_cam_active


func get_bomb_cam_zoom_level() -> int:
	return _bomb_cam_zoom


func _bomber_qa_demo() -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(2.0).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not is_instance_valid(drone):
		return
	var ground := _terrain_height_at(30.0, 0.0) \
			if not frontline_map.is_empty() else _ground_y
	drone.freeze = true
	drone.global_position = Vector3(30.0, ground + 180.0, 0.0)
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	drone.rotation = Vector3.ZERO
	await tree.create_timer(0.5).timeout
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(drone):
		return
	if OS.has_environment("DRONE_BOMBER_THERMAL"):
		_vision_mode = VisionMode.FLIR_WHITE_HOT
		_apply_vision_mode()
		if _bomb_sight != null and is_instance_valid(_bomb_sight):
			_bomb_sight.set_thermal(true)
	await tree.create_timer(2.0).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	_drop_heavy_bomb()
	# Second bomb after the first release animation, useful for the screenshot.
	await tree.create_timer(1.2).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	_drop_heavy_bomb()


func _drop_heavy_bomb() -> void:
	if is_operator_launch_active():
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or _bomb_nodes.is_empty():
		_set_flash("БОЄКОМПЛЕКТ ВИЧЕРПАНО — R ДЛЯ ПЕРЕЗАРЯДКИ" if not MenuUI.is_english()
				else "BOMBS EXPENDED — R TO REARM")
		return
	var altitude := drone.global_position.y - _terrain_height_at(
			drone.global_position.x, drone.global_position.z) \
			if not frontline_map.is_empty() else drone.global_position.y - _ground_y
	if altitude < 8.0:
		_set_flash("ЗАНИЗЬКО ДЛЯ СКИДУ" if not MenuUI.is_english() else "TOO LOW TO RELEASE")
		return
	_payload_drops += 1
	_active_dropped_payloads += 1
	var bomb: Node3D = _bomb_nodes[_bomb_nodes.size() - 1]
	var state := _bomb_release_state(drone, _bomb_kind)
	var spawn: Vector3 = state.get("origin", bomb.global_position)
	var init_v: Vector3 = state.get("velocity", drone.linear_velocity + Vector3.DOWN * 0.8)
	if is_instance_valid(_bomb_sight):
		init_v = _bomb_sight.assisted_velocity(spawn, init_v)
	_bomb_nodes.pop_back()
	bomb.visible = false
	var payload: Payload = PayloadScript.acquire(self, spawn, init_v, {
		"kind": _bomb_kind,
		"mass_override": _preset_payload_unit_mass(),
		"damage": BombBallisticsScript.damage_for(_bomb_kind),
		"blast_radius": BombBallisticsScript.blast_for(_bomb_kind),
	})
	if payload == null:
		return
	if OS.has_environment("DRONE_PAYLOAD_DEBUG"):
		print("[PAYLOAD] heavy kind=%s unit_mass=%.2f" % [
			payload.kind, payload.mass_override])
	payload.angular_velocity = Vector3(randf_range(-0.8, 0.8),
			randf_range(-1.2, 1.2), randf_range(-0.8, 0.8))
	payload.add_collision_exception_with(drone)
	payload.exploded.connect(func() -> void:
		if OS.has_environment("DRONE_PAYLOAD_DEBUG"):
			print("[PAYLOAD] heavy bomb detonated on contact")
		var cs := get_node_or_null("CombatSystem")
		if cs != null and cs.has_method("_on_payload_exploded"):
			cs.call("_on_payload_exploded"))
	var cs_now := get_node_or_null("CombatSystem")
	if cs_now != null:
		cs_now.set("ammo", _bomb_nodes.size())
	if drone.has_method("drop_payload_action"):
		drone.call("drop_payload_action")
	_bomb_cooldown = 0.55
	if _bomb_release_arm != null:
		var tw := create_tween()
		tw.tween_property(_bomb_release_arm, "rotation_degrees:x",
				_bomb_release_arm.rotation_degrees.x + 55.0, 0.08)
		tw.tween_property(_bomb_release_arm, "rotation_degrees:x",
				_bomb_release_arm.rotation_degrees.x - 55.0, 0.22)
	CombatSfxScript.play_drop(self, spawn, -2.0)
	var label := _txt("82-мм міна", "82 mm mortar") if _bomb_kind == "82mm" else _bomb_kind
	_set_message(_txt("СКИД: %s · залишилось %d", "DROP: %s · %d remaining")
			% [label, _bomb_nodes.size()])
	if _bomb_nodes.is_empty():
		_set_flash("БОЄКОМПЛЕКТ ВИЧЕРПАНО" if not MenuUI.is_english()
				else "BOMBS EXPENDED")


func _find_model_payload(node: Node) -> Node3D:
	if node == null:
		return null
	var node_name := String(node.name).to_lower()
	# "BombBay" (double b) is the authored node name.  The old single-b test
	# never matched, so the bomber's payload rack was never populated and G
	# silently did nothing.  Accept the common spellings for imported GLBs.
	if node is Node3D and (node_name == "bombbay" or node_name == "bomb_bay" \
			or node_name == "bomb bay" or node_name.begins_with("bombbay_")):
		# The heavy bomber keeps all four mines under one BombBay node.
		# Returning the container keeps the whole rack visible in FPV and lets
		# a drop hide the individual bomb instances.
		return node as Node3D
	if node is MeshInstance3D:
		var n := String(node.name).to_lower()
		if n.contains("morkovka_morkva") or n.contains("pg7") or n.contains("warhead"):
			return node as Node3D
	for child in node.get_children():
		var found := _find_model_payload(child)
		if found != null:
			return found
	if node is MeshInstance3D and String(node.name).to_lower() == "object_4" \
			and not node.get_meta("workshop_replaced_hidden", false):
		return node as Node3D
	return null


func _configure_model_for_camera(node: Node, is_fpv: bool,
		only_payload: bool = false) -> void:
	if node == null:
		return
	if node.is_in_group("drone_prop_pivot") or node.name == "PropellerAssembly":
		if node is Node3D:
			# Never show a spinning blade in the FPV lens: the front props of
			# the Grim-7 sit millimetres from the camera and sweep through the
			# near plane, producing huge clipped black arcs across the frame.
			(node as Node3D).visible = not is_fpv
		return
	if node is MeshInstance3D:
		if node.name == "VolumetricMuzzleFlash":
			return
		var mi := node as MeshInstance3D
		if mi.get_meta("workshop_replaced_hidden", false) or mi.get_meta("workshop_led_disabled", false):
			mi.visible = false
			return
		var n2 := String(mi.name).to_lower()
		if is_fpv and _is_mounted_weapon_node(mi):
			mi.visible = true
			return
		var is_warhead_part := _is_warhead_mesh_name(n2)
		var hide_warhead := _has_mounted_weapon() or not _has_hanging_warhead()
		if is_warhead_part and hide_warhead:
			mi.visible = false
			return
		if hide_warhead and _fpv_payload != null and _is_under(mi, _fpv_payload):
			mi.visible = false
			return
		if is_fpv and only_payload:
			# Combat FPV: keep only the warhead, camera/nose housing and the
			# fixed arms.  Propellers and motor bells belong to the airframe
			# silhouette, not the lens: at this camera distance they clip
			# through the near plane and fill the corners with black arcs.
			if _heavy_bomber:
				# The 2.8 m six-rotor airframe (battery cases, tanks, Starlink
				# mast) sat directly in front of the bomber lens.  Keep only
				# the external ordnance and its rack so the crew can see what
				# is left and judge the release, with a clean view of the
				# target beyond.
				mi.visible = _fpv_payload != null and _is_under(mi, _fpv_payload)
				return
			var is_front_part := n2.contains("arm_fl") or n2.contains("arm_fr") \
					or n2.contains("front_arm") or n2.contains("front_frame")
			var is_camera_part := n2.contains("cam") or n2.contains("lens") \
					or n2.contains("glass") or n2.contains("thermal")
			var is_prop_part := n2.contains("propeller") or n2.contains("prop_") \
					or n2.contains("rotor") or n2.contains("motor_f") \
					or n2.contains("motor_b")
			var is_nose_part := not _heavy_bomber and (n2.contains("nose") \
					or n2.contains("chin") or n2.contains("pitot"))
			mi.visible = not is_prop_part and ((_fpv_payload != null \
					and _is_under(mi, _fpv_payload)) \
					or is_warhead_part or is_front_part \
					or is_camera_part or is_nose_part)
			return
		var n := String(mi.name).to_lower()
		var is_cam_mesh := n.contains("camera_low") or n.contains("camera_holder") \
				or n.contains("bolt_cam") or n.contains("dji_avata2_lens") \
				or n.contains("dji_avata2_gimbal_housing") or n.contains("cam")
		var is_prop_mesh := n.contains("propeller") or n.contains("rotor_korpus") \
				or n.contains("motor_bl") or n.contains("motor_br") \
				or n.contains("motor_fl") or n.contains("motor_fr") \
				or n.contains("prop_blur")
		if is_cam_mesh or is_prop_mesh:
			mi.visible = not is_fpv
		elif not is_fpv:
			# Restore any airframe parts hidden by UFDS quad FPV when switching to chase cam.
			mi.visible = true
	for child in node.get_children():
		_configure_model_for_camera(child, is_fpv, only_payload)


## Edge-triggered poll for payload switches.  Button/key actions are handled
## immediately in `_input`; this path covers radios that expose a latching AUX
## switch as a raw Joypad Axis.  No timer or delayed coroutine is involved:
## the release/detonate method runs on the first physics tick after the toggle
## crosses its deadzone (8 ms at the project's 120 Hz physics rate).
func _poll_payload_switch_edges() -> void:
	if _chain_brief != null and _chain_brief.visible:
		return
	if BluetoothControllerInput != null and BluetoothControllerInput.is_active() \
			and not BluetoothControllerInput.is_elrs_overriding():
		_payload_axis_drop_prev = BluetoothControllerInput.is_action_active("deploy_payload")
		_payload_axis_trigger_prev = BluetoothControllerInput.is_action_active("activate_payload")
		_payload_axis_poll_ready = true
		return
	var drop_now := Input.is_action_pressed("deploy_payload")
	var trigger_now := Input.is_action_pressed("activate_payload")
	if is_operator_launch_active() or is_catapult_launch_active():
		_payload_axis_drop_prev = drop_now
		_payload_axis_trigger_prev = trigger_now
		_payload_axis_poll_ready = true
		return
	if not _payload_axis_poll_ready:
		# Swallow a switch that was already ON before the sortie started.
		_payload_axis_drop_prev = drop_now
		_payload_axis_trigger_prev = trigger_now
		_payload_axis_poll_ready = true
		return
	if drop_now and not _payload_axis_drop_prev:
		_drop_fpv_payload()
	if trigger_now and not _payload_axis_trigger_prev:
		_activate_fpv_payload()
	_payload_axis_drop_prev = drop_now
	_payload_axis_trigger_prev = trigger_now


func _drop_fpv_payload() -> void:
	if _mission_finished or _victory_scheduled or _airframe_consumed_this_life:
		return
	if is_operator_launch_active() or is_catapult_launch_active():
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		return
	if not _payload_enabled:
		return
	if _bomb_cooldown > 0.0:
		return
	if _heavy_bomber:
		_drop_heavy_bomb()
		return
	if _payload_dropped:
		return

	# In a live combat sortie CombatSystem owns ammo/scoring/health.  It used
	# to be guarded by a non-existent `active` property, so every drop fell
	# through to the freestyle path and the HUD ammo never decremented.
	var cs := get_node_or_null("CombatSystem")
	if Global.play_mode == Global.PlayMode.COMBAT:
		if cs == null or (cs.get("_lost") == true):
			return
		var dropped := bool(cs.call("drop_payload"))
		if not dropped:
			# Not armed / too low / no ammo: CombatSystem already flashed the
			# reason.  Do not hide the pylon or consume a local round.
			return
		_payload_dropped = true
		_bomb_cooldown = 0.35
		_active_dropped_payloads += 1
		_payload_ammo_left = (int(cs.get("ammo")) if cs.get("ammo") != null else 0)
		_hide_fpv_payload()
		var cs_timer := get_tree().create_timer(0.75)
		cs_timer.timeout.connect(_reset_fpv_payload)
		return

	# Standalone physical payload drop (TRAINING / SPEED freestyle practice)
	if _payload_ammo_left <= 0:
		return
	_payload_dropped = true
	_payload_drops += 1
	_active_dropped_payloads += 1
	_bomb_cooldown = 0.35
	_hide_fpv_payload()

	var drone := get_node_or_null("Drone") as Drone
	var drop_pos := global_position + Vector3.DOWN * 0.4
	var drop_vel := Vector3.DOWN * 1.5
	if drone != null:
		var state := BombBallisticsScript.release_state(drone)
		drop_pos = state.get("origin", drop_pos)
		drop_vel = state.get("velocity", drop_vel)
		if is_instance_valid(_bomb_sight):
			drop_vel = _bomb_sight.assisted_velocity(drop_pos, drop_vel)
	_payload_ammo_left = maxi(_payload_ammo_left - 1, 0)
	var unit_mass := _preset_payload_unit_mass()
	var payload: Payload = PayloadScript.acquire(self, drop_pos, drop_vel, {
		"kind": BombBallisticsScript.kind_for_mass(unit_mass),
		"mass_override": unit_mass,
		"damage": 480.0,
		"blast_radius": 9.5,
	})
	if payload == null:
		return
	payload.exploded.connect(notify_payload_exploded)
	if OS.has_environment("DRONE_PAYLOAD_DEBUG"):
		print("[PAYLOAD] preset=%d kind=%s unit_mass=%.2f" % [
			Global.drone_preset, payload.kind, unit_mass])
	if drone != null:
		payload.add_collision_exception_with(drone)
		if drone.has_method("drop_payload_action"):
			var dropped_w: float = drone.drop_payload_action()
			if dropped_w > 0.001:
				_set_message(_txt("СКИД: -%.2f кг (ТЯГА ЗРОСЛА)",
						"PAYLOAD DROP: -%.2f kg (THRUST INCREASED)") % dropped_w)
	payload.angular_velocity = Vector3(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	CombatSfxScript.play_drop(self, drop_pos, -2.5)

	var timer := get_tree().create_timer(0.75)
	timer.timeout.connect(_reset_fpv_payload)


func _is_mounted_weapon_node(node: Node) -> bool:
	var cur := node
	while cur != null and cur != _model_root:
		if cur.name == "MountedWeaponVisual":
			return true
		cur = cur.get_parent()
	return false


func _has_mounted_weapon() -> bool:
	return _weapon_controller != null and is_instance_valid(_weapon_controller) \
			and _weapon_controller.has_method("get_weapon_id") \
			and str(_weapon_controller.call("get_weapon_id")) != "none"


func _is_warhead_mesh_name(lower_name: String) -> bool:
	var src_glb := ""
	if _model_root != null and is_instance_valid(_model_root) and _model_root.has_meta("source_glb"):
		src_glb = str(_model_root.get_meta("source_glb"))
	return DroneCatalog.is_warhead_mesh_name(lower_name, src_glb)


func _has_hanging_warhead() -> bool:
	if _has_mounted_weapon():
		return false
	if _payload_dropped:
		return false
	var is_freestyle := Global != null and Global.play_mode == Global.PlayMode.TRAINING \
			and not Global.combat_training
	if is_freestyle:
		return DroneCatalog.supports_payload_actions(Global.drone_preset)
	if not _payload_enabled:
		return false
	var p := DroneCatalog.preset(Global.drone_preset)
	if bool(p.get("has_drop", false)):
		return _ammo_count() > 0
	return true


func _set_warhead_meshes_visible(show: bool) -> void:
	if _heavy_bomber or _model_root == null or not is_instance_valid(_model_root):
		return
	var vis := show and not _has_mounted_weapon()
	DroneCatalog.set_warhead_meshes_visible(_model_root, vis)


func _hide_fpv_payload() -> void:
	if _fpv_payload != null and is_instance_valid(_fpv_payload):
		_fpv_payload.visible = false
	_set_warhead_meshes_visible(false)


## Kamikaze / loitering warhead activation (the second payload button, next to
## the bomber's drop).  Detonates the drone's warhead where it is, damages every
## combat target in the blast radius and respawns the operator after a short
## pause.  Bombers with a physical drop are told to use the drop button.
func _activate_fpv_payload(contact: Node = null) -> void:
	if _mission_finished or _victory_scheduled or _airframe_consumed_this_life:
		return
	if is_operator_launch_active() or is_catapult_launch_active():
		return
	if _has_mounted_weapon():
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		return
	if not _payload_enabled or _payload_dropped:
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	if bool(p.get("has_drop", false)) and not bool(p.get("kamikaze", false)):
		_set_flash(_txt("У цього дрона немає БЧ — використайте СКИД (G)",
				"THIS AIRCRAFT HAS NO WARHEAD — USE DROP (G)"))
		return
	if bool(p.get("has_drop", false)) and _ammo_count() <= 0:
		_set_flash(_txt("БЧ ВЖЕ СКИНУТО — ПЕРЕЗАРЯДКА (R)",
				"WARHEAD ALREADY DROPPED — RELOAD (R)"))
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not is_instance_valid(drone):
		return
	_payload_dropped = true
	_payload_drops += 1
	if bool(p.get("has_drop", false)):
		_payload_ammo_left = 0
		_hide_fpv_payload()
		var cs := get_node_or_null("CombatSystem")
		if cs != null:
			cs.set("ammo", 0)
			if cs.has_method("_update_hud"):
				cs.call("_update_hud")
	var at := drone.global_position
	var explosion := ExplosionScript.spawn(self, at + Vector3.UP * 0.4, WARHEAD_RADIUS, WARHEAD_DAMAGE)
	if explosion != null:
		explosion.direct_target = ExplosionScript.damage_owner(contact)
		explosion.payload_strike = true
		explosion.damage_resolved.connect(_show_strike_feedback, CONNECT_ONE_SHOT)
	CombatSfxScript.play_boom(self, at, 6.0, true, true)
	Haptics.trigger_explosion(1.15)
	var has_next_airframe := consume_sortie_airframe("STRIKE")
	_airframe_consumed_this_life = true
	_set_flash(_txt("БЧ АКТИВОВАНО", "WARHEAD DETONATED") if has_next_airframe else _txt("БЧ АКТИВОВАНО · ОСТАННІЙ БОРТ", "WARHEAD DETONATED · FINAL AIRFRAME"))
	var kc_active_now := _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active()
	# Take the drone out of the simulation without triggering a crash message.
	drone.visible = false
	drone.set_deferred("freeze", true)
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	_refresh_model_visibility()
	if not has_next_airframe:
		_pending_kamikaze_respawn = false
		return
	if kc_active_now:
		_pending_kamikaze_respawn = true
	else:
		if _kamikaze_respawn_timer == null or not is_instance_valid(_kamikaze_respawn_timer):
			_kamikaze_respawn_timer = Timer.new()
			_kamikaze_respawn_timer.name = "KamikazeRespawnTimer"
			_kamikaze_respawn_timer.one_shot = true
			_kamikaze_respawn_timer.timeout.connect(_on_kamikaze_respawn_timer_timeout)
			add_child(_kamikaze_respawn_timer)
		_kamikaze_respawn_timer.start(2.4)


func _show_strike_feedback(hit: bool, destroyed: bool) -> void:
	if hit:
		preload("res://combat/vtx_loss.gd").show_hit(self, destroyed)


func _on_kamikaze_respawn_timer_timeout() -> void:
	if not is_inside_tree() or _mission_finished or _victory_scheduled or _pending_combat_complete:
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_pending_kamikaze_respawn = true
		return
	call_deferred("_execute_kamikaze_respawn")


func _execute_kamikaze_respawn() -> void:
	var loss := get_node_or_null("VtxLoss")
	if loss != null and loss.visible:
		await loss.finished
	if not is_inside_tree() or _mission_finished:
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not is_instance_valid(drone) or not drone.is_inside_tree():
		return
	drone.visible = true
	drone.freeze = false
	_payload_dropped = false
	_reset_fpv_payload()
	_refresh_model_visibility()
	_respawn_and_rearm()


func request_kamikaze_respawn_after_replay() -> void:
	if _mission_finished or _victory_scheduled or _pending_combat_complete:
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		_pending_kamikaze_respawn = true
		return
	_execute_kamikaze_respawn()


func notify_payload_exploded() -> void:
	_active_dropped_payloads = maxi(0, _active_dropped_payloads - 1)
	if _mission_finished or _victory_scheduled or _pending_combat_complete:
		return
	if Global.play_mode != Global.PlayMode.COMBAT and not Global.combat_training:
		return
	_resolve_payload_explosion_after_damage()


func _resolve_payload_explosion_after_damage() -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(self):
		return
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(self) \
			or _mission_finished or _victory_scheduled or _pending_combat_complete:
		return
	var rem := _bomb_nodes.size() if _heavy_bomber else _ammo_count()
	if rem > 0 or _active_dropped_payloads > 0:
		return
	var kc_active := _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active()
	if kc_active:
		# Target was destroyed and automatic recon replay is playing:
		# auto-reset cleanly the moment the replay finishes (never mid-replay, never on a miss).
		_pending_post_drop_rearm = true
		return
	# Missed or non-lethal drop: never auto-reset — let the pilot keep flying and choose R / Craft switch.
	if Global.play_mode == Global.PlayMode.COMBAT:
		_set_flash(_txt("БОЄКОМПЛЕКТ ВИЧЕРПАНО — R (ПЕРЕЗАРЯДКА) АБО «БОРТ»",
				"AMMO EXPENDED — R (REARM) OR SWITCH CRAFT"))


func _execute_drop_rearm() -> void:
	_pending_post_drop_rearm = false
	_kill_cam_paused_drone = false
	if _mission_finished or _victory_scheduled:
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone != null and is_instance_valid(drone):
		drone.freeze = false
	_payload_dropped = false
	_payload_ammo_left = int(DroneCatalog.preset(Global.drone_preset).get("payload", 0))
	var cs := get_node_or_null("CombatSystem")
	if cs != null:
		cs.set("ammo", _payload_ammo_left)
		cs.set("_lost", false)
		if cs.has_method("_update_hud"):
			cs.call("_update_hud")
	_reset_fpv_payload()
	_refresh_model_visibility()
	_respawn_and_rearm()


func is_operator_launch_active() -> bool:
	return _operator_launch != null and is_instance_valid(_operator_launch) \
			and _operator_launch.has_method("is_active") \
			and bool(_operator_launch.call("is_active"))


func _clear_operator_launch() -> void:
	if _operator_launch != null and is_instance_valid(_operator_launch):
		if _operator_launch.has_method("cleanup"):
			_operator_launch.call("cleanup")
		if _operator_launch.get_parent() == self:
			remove_child(_operator_launch)
		_operator_launch.queue_free()
		_operator_launch = null
	var stray_pack := get_node_or_null("OperatorRelayPack")
	if stray_pack != null and is_instance_valid(stray_pack):
		stray_pack.queue_free()


func _start_operator_launch() -> bool:
	_clear_operator_launch()
	if not _should_use_operator_launch():
		return false
	var op_node: Node = OperatorLaunchControllerScript.new()
	op_node.name = "OperatorLaunchController"
	add_child(op_node)
	if op_node.has_method("begin") and bool(op_node.call("begin", self)):
		_operator_launch = op_node
		return true
	push_warning("[BigLevel] OperatorLaunchController.begin failed — skipping cleanly to avoid 95% hang")
	if op_node.get_parent() == self:
		remove_child(op_node)
	op_node.queue_free()
	_operator_launch = null
	var fallback_drone := get_node_or_null("Drone") as Node3D
	if fallback_drone != null:
		fallback_drone.visible = true
	var fallback_cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if fallback_cam != null:
		fallback_cam.current = true
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	return false


func is_catapult_launch_active() -> bool:
	return _catapult_launch != null and is_instance_valid(_catapult_launch) \
			and _catapult_launch.has_method("is_active") \
			and bool(_catapult_launch.call("is_active"))


func _should_use_catapult_launch() -> bool:
	if Global == null:
		return false
	if not FixedWingCatapultScript.is_fixed_wing_preset(Global.drone_preset):
		return false
	if Global.play_mode == Global.PlayMode.TUTORIAL or Global.game_mode == Global.GameMode.RACE:
		return false
	if OS.get_environment("DRONE_NO_CATAPULT").strip_edges() == "1":
		return false
	var env_cat := OS.get_environment("DRONE_CATAPULT_LAUNCH").strip_edges().to_lower()
	if env_cat == "1" or env_cat == "true":
		return true
	for qa_env in ["DRONE_AUTOTEST", "DRONE_AUTOTEST_COMBAT", "DRONE_FULLTEST",
			"DRONE_FLYTEST", "DRONE_STABILITY_TEST", "DRONE_PAYLOAD_TEST",
			"DRONE_KAMIKAZE_TEST", "DRONE_DROP_TEST", "DRONE_RETRY_TEST",
			"DRONE_SHOT_TEST", "DRONE_MISSION_DEMO", "DRONE_EXPLOSION_DEMO",
			"DRONE_DROP_DEMO", "DRONE_WINDOW_DEMO", "DRONE_CRANE_DEMO",
			"DRONE_STATION_DEMO", "DRONE_PAUSE_DEMO", "DRONE_PAUSE_TEST",
			"DRONE_DIAG", "DRONE_SCREENSHOT", "DRONE_SHOWCASE", "DRONE_CLEAN_SHOT",
			"DRONE_BOMBER_TEST", "DRONE_HYDRO_RAM_TEST"]:
		if OS.has_environment(qa_env):
			return false
	return true


func _setup_or_reset_catapult() -> bool:
	if not _should_use_catapult_launch():
		_clear_catapult()
		return false
	if _catapult_launch != null and is_instance_valid(_catapult_launch):
		_catapult_launch.call("reset_to_rail")
		return true
	var cat_node := FixedWingCatapultScript.new()
	cat_node.name = "FixedWingCatapultController"
	add_child(cat_node)
	if bool(cat_node.call("begin", self)):
		_catapult_launch = cat_node
		return true
	cat_node.queue_free()
	_catapult_launch = null
	return false


func _clear_catapult() -> void:
	if _catapult_launch != null and is_instance_valid(_catapult_launch):
		if _catapult_launch.has_method("cleanup"):
			_catapult_launch.call("cleanup")
		_catapult_launch.queue_free()
		_catapult_launch = null


func force_close_operator_launch(restore_hud: bool = true) -> void:
	if _operator_launch != null and is_instance_valid(_operator_launch):
		if _operator_launch.has_method("force_close_to_fpv"):
			_operator_launch.call("force_close_to_fpv", false)
		elif _operator_launch.has_method("cleanup"):
			_operator_launch.call("cleanup")
	if restore_hud:
		_restore_full_flight_hud_after_operator()


func _restore_full_flight_hud_after_operator() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d != null and is_instance_valid(d):
		d.visible = true
		_drone_prev_pos = d.global_position
		_drone_last_speed = 0.0
		_drone_peak_speed = 0.0
		var fpv_cam := d.get_node_or_null("FPVCamera") as Camera3D
		if fpv_cam != null and is_instance_valid(fpv_cam):
			fpv_cam.current = true
			camera = fpv_cam
	_refresh_model_visibility()
	var tc := _touch_controls if (_touch_controls != null and is_instance_valid(_touch_controls)) \
			else get_node_or_null("/root/TouchControls")
	if tc != null and is_instance_valid(tc):
		_touch_controls = tc
		var want_touch := _is_mobile_runtime() \
				or (tc.has_method("_should_enable") and bool(tc.call("_should_enable")))
		if want_touch:
			if tc.has_method("set_enabled"):
				tc.call("set_enabled", true)
			elif tc is CanvasLayer:
				(tc as CanvasLayer).visible = true
			if tc.has_method("reapply_layout"):
				tc.call("reapply_layout")
	_osd_visible = true
	_apply_osd()
	var fov_ov := get_node_or_null("FPVOverlay")
	if fov_ov is CanvasLayer and fov_ov.has_method("_update_auto_visibility"):
		fov_ov.call("_update_auto_visibility")
	var help_ov := get_node_or_null("Help")
	if help_ov is CanvasLayer:
		(help_ov as CanvasLayer).visible = false
	_update_hud()
	_update_nav_marker()


func _should_use_operator_launch() -> bool:
	if Global == null:
		return false
	# Fixed-wing aircraft / gliders launch from the pneumatic rail catapult, not from operator hands.
	if FixedWingCatapultScript.is_fixed_wing_preset(Global.drone_preset):
		return false
	if Global.play_mode != Global.PlayMode.COMBAT:
		return false
	if Global.combat_training or Global.game_mode == Global.GameMode.RACE:
		return false
	if not Global.is_operator_first_person_launch_enabled():
		return false
	var env_override := OS.get_environment("DRONE_OPERATOR_LAUNCH").strip_edges().to_lower()
	if env_override == "1" or env_override == "true":
		return true
	for qa_env in ["DRONE_AUTOTEST", "DRONE_AUTOTEST_COMBAT", "DRONE_FULLTEST",
			"DRONE_FLYTEST", "DRONE_STABILITY_TEST", "DRONE_PAYLOAD_TEST",
			"DRONE_KAMIKAZE_TEST", "DRONE_DROP_TEST", "DRONE_RETRY_TEST",
			"DRONE_SHOT_TEST", "DRONE_MISSION_DEMO", "DRONE_EXPLOSION_DEMO",
			"DRONE_DROP_DEMO", "DRONE_WINDOW_DEMO", "DRONE_CRANE_DEMO",
			"DRONE_STATION_DEMO", "DRONE_PAUSE_DEMO", "DRONE_PAUSE_TEST",
			"DRONE_DIAG", "DRONE_SCREENSHOT", "DRONE_SHOWCASE", "DRONE_CLEAN_SHOT",
			"DRONE_BOMBER_TEST", "DRONE_HYDRO_RAM_TEST"]:
		if OS.has_environment(qa_env):
			return false
	return true


func open_drone_switcher() -> void:
	if is_operator_launch_active():
		return
	if _mission_finished:
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		return
	if _drone_switcher != null and is_instance_valid(_drone_switcher) \
			and _drone_switcher.has_method("is_open") and bool(_drone_switcher.call("is_open")):
		return
	if _drone_switcher == null or not is_instance_valid(_drone_switcher):
		_drone_switcher = MissionDroneSwitcherScript.new()
		_drone_switcher.name = "MissionDroneSwitcher"
		_drone_switcher.connect("drone_selected", Callable(self, "switch_drone_in_mission"))
		add_child(_drone_switcher)
	_drone_switcher.call("open", self, Global.drone_preset)


func switch_drone_in_mission(new_preset: int) -> bool:
	if _mission_finished or _victory_scheduled or (_airframes_limited() and _sortie_airframes_left <= 0):
		return false
	if new_preset < 0 or new_preset >= DroneCatalog.count():
		return false
	var is_combat_or_ct := Global.play_mode == Global.PlayMode.COMBAT \
			or (Global.play_mode == Global.PlayMode.TRAINING and Global.combat_training)
	if is_combat_or_ct and DroneCatalog.is_uman(new_preset):
		return false
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not is_instance_valid(drone):
		return false
	Global.drone_preset = new_preset
	_payload_dropped = false
	_active_dropped_payloads = 0
	_pending_post_drop_rearm = false
	_pending_kamikaze_respawn = false
	_kill_cam_paused_drone = false
	DroneCatalog.apply_to_drone(drone, new_preset)
	_sync_fpv_drone_model(true, true, false)
	_setup_drone_weapon()
	var p := DroneCatalog.preset(new_preset)
	var is_combat_uav := bool(p.get("combat", false))
	var has_drop := bool(p.get("has_drop", false))
	var cs := get_node_or_null("CombatSystem")
	if cs != null:
		var new_count := int(p.get("payload", 3)) if (is_combat_uav and has_drop) else 0
		cs.set("payload_count", new_count)
		cs.set("ammo", new_count)
		cs.set("_lost", false)
		if cs.has_method("_update_hud"):
			cs.call("_update_hud")
	if _has_bomb_sight():
		_setup_bomber_systems()
	elif _bomb_sight != null and is_instance_valid(_bomb_sight):
		_bomb_sight.visible = false
		_bomb_sight.force_recompute()
	if _bomb_cam_active and not has_drop:
		_deactivate_bomb_drop_camera()
	_respawn_and_rearm()
	if TouchControls != null:
		if TouchControls.has_method("reapply_layout"):
			TouchControls.call("reapply_layout")
		elif TouchControls.has_method("_sync_payload_buttons"):
			TouchControls.call("_sync_payload_buttons")
	apply_hud_customization()
	_update_hud()
	_set_flash(_txt("БОРТ ЗМІНЕНО: %s", "AIRCRAFT SWITCHED: %s")
			% DroneCatalog.get_drone_name(new_preset))
	return true


func _reset_fpv_payload() -> void:
	_payload_dropped = false
	if _has_mounted_weapon():
		_payload_enabled = false
		if _fpv_payload != null and is_instance_valid(_fpv_payload):
			_fpv_payload.visible = false
		_set_warhead_meshes_visible(false)
		return
	if _fpv_payload == null or not is_instance_valid(_fpv_payload):
		_set_warhead_meshes_visible(_has_hanging_warhead())
		return
	if _heavy_bomber:
		var is_freestyle := Global != null and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training
		_bomb_nodes.clear()
		for child in _fpv_payload.get_children():
			if child is Node3D and String(child.name).begins_with("Bomb_"):
				(child as Node3D).visible = true
				_bomb_nodes.append(child as Node3D)
		_payload_enabled = not is_freestyle
		var cs := get_node_or_null("CombatSystem")
		if cs != null:
			cs.set("ammo", _bomb_nodes.size())
		return
	_fpv_payload.transform = _payload_rest
	var show_payload := _has_hanging_warhead()
	_fpv_payload.visible = show_payload
	_set_warhead_meshes_visible(show_payload)


func _apply_fpv_rig() -> void:
	var drone := get_node_or_null("Drone")
	if drone != null:
		var root := drone.get_node_or_null("DroneModel") as Node3D
		if root != null:
			_model_root = root
			_fpv_rig = root
	_refresh_model_visibility()


func _apply_osd() -> void:
	if _hud != null:
		_hud.visible = _osd_visible
	var combat_hud := get_node_or_null("CombatHUD")
	if combat_hud is CanvasLayer:
		# Target/HP readouts belong to combat only; keep speed/training clean.
		(combat_hud as CanvasLayer).visible = _osd_visible \
				and Global.play_mode == Global.PlayMode.COMBAT
		for sub in ["Root/TopRight", "Root/Message", "Root/Hint"]:
			var item := combat_hud.get_node_or_null(sub) as CanvasItem
			if item != null:
				item.visible = false
	if OS.has_environment("SHOT_PATH"):
		var help := get_node_or_null("Help") as CanvasLayer
		if help != null:
			help.visible = false
		if _hud_message != null:
			_hud_message.visible = false
	var drone := get_node_or_null("Drone")
	if drone != null:
		if drone.has_method("_on_hud_config_updated"):
			drone._on_hud_config_updated()
		var drone_hud = drone.get("hud")
		if drone_hud is CanvasItem:
			var is_fpv := camera != null and camera.name == "FPVCamera"
			(drone_hud as CanvasItem).visible = _osd_visible and is_fpv
	_apply_stick_overlay()


func _on_touch_mode_changed(_using_touch: bool) -> void:
	# Touch mode has its own sticks at the screen corners; the centre-bottom
	# radio visualiser would duplicate them.
	_apply_stick_overlay()


## Bottom stick indicators in every mission, tied to the "Індикатори стіків"
## HUD switch. The drone's built-in stick widgets are hidden so only these show.
func _apply_stick_overlay() -> void:
	var on := bool(GameSettings.hud_config.get("sticks", true))
	if _touch_controls != null and (_touch_controls.get("enabled") == true) \
			and (_touch_controls.get("touch_mode") == true) \
			and not bool(GameSettings.hud_config.get("mobile_stream_mode", false)):
		on = false
	if _stick_overlay != null:
		_stick_overlay.visible = on
	var drone := get_node_or_null("Drone")
	if drone != null:
		var drone_hud = drone.get("hud")
		if drone_hud != null and drone_hud.has_method("show_component"):
			drone_hud.show_component(HUD.Component.STICKS, false)


func _refresh_arcade_summary(record: Dictionary, points: int, coins: int) -> void:
	var card := _results_stats.get_parent()
	var previous := card.get_node_or_null("ArcadeSummary")
	if previous != null:
		card.remove_child(previous)
		previous.queue_free()
	_results_stats.visible = true
	if _mission_failed or _rings_total <= 0 or _rings_passed < _rings_total:
		return
	var summary := preload("res://GUI/mobile/ArcadeSummary.gd").new()
	summary.name = "ArcadeSummary"
	summary.configure(_is_en(), _mission_time, record, _rings_total, points, coins)
	_results_stats.hide()
	card.add_child(summary)
	_results_kicker.text = _txt("ФРІСТАЙЛ  /  НА ЧАС", "FREESTYLE  /  TIME TRIAL")
	_results_title.text = _txt("ТРАСУ ПРОЙДЕНО", "COURSE COMPLETE")


func _build_results() -> void:
	_results = Control.new()
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.process_mode = Node.PROCESS_MODE_ALWAYS
	_results.visible = false
	_results.theme = MenuUI.theme()
	if _is_mobile_runtime():
		_results_canvas_layer = CanvasLayer.new()
		_results_canvas_layer.name = "MobileResultsCanvasLayer"
		_results_canvas_layer.layer = 120
		_results_canvas_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_results_canvas_layer)
		_results_canvas_layer.add_child(_results)
	else:
		# Preserve the original desktop canvas and sort order.
		_hud.add_child(_results)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.025, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 0)
	panel.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(Color(0.055, 0.056, 0.064, 0.96),
			VoltThemeScript.YELLOW_BORDER, 2, 18, 34, 26, 20))
	center.add_child(panel)
	_results_panel = panel

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var kicker := Label.new()
	kicker.text = _txt("ЗВІТ ВИЛЬОТУ // VOLT", "SORTIE DEBRIEF // VOLT")
	kicker.add_theme_font_override("font", VoltThemeScript.font_mono())
	kicker.add_theme_font_size_override("font_size", 13)
	kicker.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(kicker)
	_results_kicker = kicker

	var title := Label.new()
	title.text = _txt("МІСІЮ ВИКОНАНО", "MISSION COMPLETE")
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	title.add_theme_constant_override("outline_size", 3)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_results_title = title

	var div_top := ColorRect.new()
	div_top.color = VoltThemeScript.BORDER
	div_top.custom_minimum_size = Vector2(0, 1)
	box.add_child(div_top)

	var stats_card := PanelContainer.new()
	stats_card.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(Color(1.0, 1.0, 1.0, 0.035),
			VoltThemeScript.BORDER, 1, 12, 22, 16, 0))
	box.add_child(stats_card)

	_results_stats = Label.new()
	_results_stats.add_theme_font_override("font", VoltThemeScript.font_mono())
	_results_stats.add_theme_font_size_override("font_size", 16)
	_results_stats.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	_results_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_card.add_child(_results_stats)

	_results_career_label = Label.new()
	_results_career_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_results_career_label.add_theme_font_size_override("font_size", 15)
	_results_career_label.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_results_career_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_career_label.visible = false
	box.add_child(_results_career_label)

	_results_career_bar = ProgressBar.new()
	_results_career_bar.min_value = 0.0
	_results_career_bar.max_value = 100.0
	_results_career_bar.value = 0.0
	_results_career_bar.show_percentage = false
	_results_career_bar.custom_minimum_size = Vector2(500, 10)
	_results_career_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	bar_bg.set_corner_radius_all(99)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = VoltThemeScript.YELLOW
	bar_fill.set_corner_radius_all(99)
	_results_career_bar.add_theme_stylebox_override("background", bar_bg)
	_results_career_bar.add_theme_stylebox_override("fill", bar_fill)
	_results_career_bar.visible = false
	box.add_child(_results_career_bar)

	var div_bot := ColorRect.new()
	div_bot.color = VoltThemeScript.BORDER
	div_bot.custom_minimum_size = Vector2(0, 1)
	box.add_child(div_bot)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	_next_mission_btn = Button.new()
	_next_mission_btn.text = _txt("НАСТУПНА МІСІЯ  →", "NEXT MISSION  →")
	_next_mission_btn.custom_minimum_size = Vector2(0, 56)
	_next_mission_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_mission_btn.visible = false
	VoltThemeScript.apply_button_variant(_next_mission_btn, "primary", 12, 16, 10)
	_next_mission_btn.add_theme_font_override("font", VoltThemeScript.font_display())
	_next_mission_btn.add_theme_font_size_override("font_size", 15)
	_next_mission_btn.pressed.connect(_on_next_mission_pressed)
	buttons.add_child(_next_mission_btn)
	_results_lb_btn = Button.new()
	_results_lb_btn.text = _txt("ТАБЛИЦЯ ЛІДЕРІВ", "LEADERBOARD")
	_results_lb_btn.custom_minimum_size = Vector2(0, 56)
	_results_lb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_lb_btn.visible = get_node_or_null("/root/GameCenter") != null
	VoltThemeScript.apply_button_variant(_results_lb_btn, "secondary", 12, 16, 10)
	_results_lb_btn.add_theme_font_size_override("font_size", 15)
	_results_lb_btn.pressed.connect(_on_leaderboard_pressed)
	buttons.add_child(_results_lb_btn)
	var retry := Button.new()
	retry.text = _txt("ПРОЙТИ ЩЕ РАЗ", "RETRY")
	retry.custom_minimum_size = Vector2(0, 56)
	retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	VoltThemeScript.apply_button_variant(retry, "secondary", 12, 16, 10)
	retry.add_theme_font_size_override("font_size", 15)
	retry.pressed.connect(_on_retry_pressed)
	buttons.add_child(retry)
	_results_retry_btn = retry
	var menu := Button.new()
	menu.text = _txt("ГОЛОВНЕ МЕНЮ", "MAIN MENU")
	menu.custom_minimum_size = Vector2(0, 56)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	VoltThemeScript.apply_button_variant(menu, "secondary", 12, 16, 10)
	menu.add_theme_font_size_override("font_size", 15)
	menu.pressed.connect(_on_menu_pressed)
	buttons.add_child(menu)
	box.add_child(buttons)

	_next_mission_btn.focus_neighbor_right = retry.get_path()
	retry.focus_neighbor_left = _next_mission_btn.get_path()
	retry.focus_neighbor_right = menu.get_path()
	menu.focus_neighbor_left = retry.get_path()
	retry.grab_focus()


func _on_leaderboard_pressed() -> void:
	var gc := get_node_or_null("/root/GameCenter")
	if gc != null:
		if gc.has_method("show_leaderboard"):
			gc.call("show_leaderboard")
			return
		if gc.has_method("show_leaderboards"):
			gc.call("show_leaderboards")
			return
	_set_flash(_txt("ТАБЛИЦЯ ЛІДЕРІВ НЕДОСТУПНА ОФЛАЙН", "LEADERBOARD UNAVAILABLE OFFLINE"))


func _build_chain_briefing() -> void:
	_chain_brief = Control.new()
	_chain_brief.name = "ChainBriefing"
	_chain_brief.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chain_brief.process_mode = Node.PROCESS_MODE_ALWAYS
	_chain_brief.visible = false
	_chain_brief.theme = MenuUI.theme()
	if _is_mobile_runtime():
		_chain_brief_layer = CanvasLayer.new()
		_chain_brief_layer.name = "MobileBriefingCanvasLayer"
		_chain_brief_layer.layer = 120
		_chain_brief_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		_chain_brief_layer.visible = false
		add_child(_chain_brief_layer)
		_chain_brief_layer.add_child(_chain_brief)
	else:
		_hud.add_child(_chain_brief)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.025, 0.90)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chain_brief.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chain_brief.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 0)
	panel.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(Color(0.055, 0.056, 0.064, 0.96),
			VoltThemeScript.YELLOW_BORDER, 2, 18, 34, 26, 20))
	center.add_child(panel)
	_chain_brief_panel = panel

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var code := Label.new()
	code.text = _txt("БРИФІНГ КАМПАНІЇ  ·  TAC-%02d / 20",
			"CAMPAIGN BRIEFING  ·  TAC-%02d / 20") % Global.combat_mission
	code.add_theme_font_override("font", VoltThemeScript.font_mono())
	code.add_theme_font_size_override("font_size", 13)
	code.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	box.add_child(code)

	var title := Label.new()
	title.text = _combat_mission_banner(Global.combat_mission)
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	title.add_theme_constant_override("outline_size", 3)
	box.add_child(title)

	var div := ColorRect.new()
	div.color = VoltThemeScript.BORDER
	div.custom_minimum_size = Vector2(0, 1)
	box.add_child(div)

	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(Color(1.0, 1.0, 1.0, 0.035),
			VoltThemeScript.BORDER, 1, 12, 20, 14, 0))
	box.add_child(info_card)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 10)
	info_card.add_child(info_vb)

	var tasks := Label.new()
	tasks.text = _mission_chain_tasks(Global.combat_mission)
	tasks.add_theme_font_override("font", VoltThemeScript.font_ui())
	tasks.add_theme_font_size_override("font_size", 16)
	tasks.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	tasks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(tasks)

	var phases := Label.new()
	phases.text = _mission_phase_plan_text(Global.combat_mission)
	phases.add_theme_font_override("font", VoltThemeScript.font_mono())
	phases.add_theme_font_size_override("font_size", 14)
	phases.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	phases.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(phases)

	var progress := Label.new()
	progress.text = _txt(
		"КАМПАНІЯ %d/20 · ★ %d/60 · СКЛАДНІСТЬ: %s · ЛІМІТ: %s",
		"CAMPAIGN %d/20 · ★ %d/60 · DIFFICULTY: %s · TIME LIMIT: %s") % [
		Global.campaign_completed_count(), Global.campaign_stars_total(),
		Global.get_difficulty_name(), _format_countdown(Global.get_difficulty_time_limit())]
	progress.add_theme_font_override("font", VoltThemeScript.font_mono())
	progress.add_theme_font_size_override("font_size", 13)
	progress.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
	box.add_child(progress)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	box.add_child(actions)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_chain_brief_start = Button.new()
	_chain_brief_start.text = _txt("  ▶  ПОЧАТИ ВИЛІТ  ", "  ▶  START SORTIE  ")
	_chain_brief_start.custom_minimum_size = Vector2(300, 56)
	VoltThemeScript.apply_button_variant(_chain_brief_start, "primary", 12, 20, 10)
	_chain_brief_start.add_theme_font_override("font", VoltThemeScript.font_display())
	_chain_brief_start.add_theme_font_size_override("font_size", 16)
	_chain_brief_start.pressed.connect(_close_chain_briefing)
	actions.add_child(_chain_brief_start)


func _mission_chain_tasks(mission_id: int) -> String:
	var row := MissionCatalog.get_campaign_entry(mission_id)
	return _txt("ЗАВДАННЯ: %s\nОбов’язкових цілей: %d", "MISSION: %s\nRequired targets: %d") % [
		row["win_en" if _is_en() else "win_ua"], _mission_targets_total]


func _mission_phase_plan_text(_mission_id: int) -> String:
	return _txt(
		"ФАЗИ: РОЗВІДКА (утримуйте зону 3 с) → УДАР (знищте всі обов’язкові цілі).",
		"PHASES: RECON (hold the zone for 3 s) → STRIKE (destroy all required targets).")


func _show_chain_briefing() -> void:
	if _chain_brief == null:
		return
	if OS.has_environment("DRONE_SKIP_BRIEFING"):
		return
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_briefing_hid_touch = false
	if _touch_controls != null and (_touch_controls.get("enabled") == true):
		_briefing_hid_touch = true
		if _touch_controls.has_method("set_enabled"):
			_touch_controls.call("set_enabled", false)
		elif _touch_controls is CanvasLayer:
			(_touch_controls as CanvasLayer).visible = false
	if _chain_brief_layer != null:
		_chain_brief_layer.visible = true
	_chain_brief.visible = true
	if _chain_brief_panel != null:
		VoltThemeScript.animate_pop_in(_chain_brief_panel, 0.18)
	if _chain_brief_start != null:
		_chain_brief_start.grab_focus()


func _close_chain_briefing() -> void:
	if _chain_brief != null:
		_chain_brief.visible = false
	if _chain_brief_layer != null:
		_chain_brief_layer.visible = false
	if _briefing_hid_touch and _touch_controls != null and not is_operator_launch_active():
		_briefing_hid_touch = false
		if _touch_controls.has_method("set_enabled"):
			_touch_controls.call("set_enabled", true)
		elif _touch_controls is CanvasLayer:
			(_touch_controls as CanvasLayer).visible = true
	get_tree().paused = false
	if is_operator_launch_active():
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if _is_mobile_runtime():
		_set_flash(_txt("АРМ — УВІМКНУТИ ДВИГУНИ · ПІСЛЯ АРМУ ПОЧНЕТЬСЯ МІСІЯ",
				"TAP ARM TO START MOTORS · THE MISSION BEGINS WHEN ARMED"))
	else:
		_set_flash(_txt("ARM — УВІМКНУТИ ДВИГУНИ · ПІСЛЯ АРМУ ПОЧНЕТЬСЯ МІСІЯ",
				"PRESS ARM TO START MOTORS · THE MISSION BEGINS WHEN ARMED"))


func _set_flash(text: String) -> void:
	text = MenuUI.translate_text(text)
	if _hud_message != null and is_instance_valid(_hud_message):
		_hud_message.text = text
		_hud_message.visible = not text.is_empty()
	_flash_token += 1
	var token := _flash_token
	var tree := get_tree()
	if tree == null:
		return
	# Short-lived callouts (weather, gates, boost) must not camp in the middle
	# of the screen for the whole flight.
	await tree.create_timer(3.0).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	if token == _flash_token and _hud_message != null and is_instance_valid(_hud_message) \
			and _hud_message.text == text:
		_hud_message.text = ""
		_hud_message.visible = false


func _set_message(text: String) -> void:
	text = MenuUI.translate_text(text)
	if _hud_message != null:
		_hud_message.text = text
		_hud_message.visible = not text.is_empty()


func _format_time(value: float) -> String:
	var minutes := int(value) / 60
	var seconds := int(value) % 60
	var hundredths := int((value - floor(value)) * 100.0)
	return "%02d:%02d.%02d" % [minutes, seconds, hundredths]


func _format_countdown(seconds_left: float) -> String:
	var whole := maxi(0, int(ceil(seconds_left)))
	var minutes := whole / 60
	var seconds := whole % 60
	return "%02d:%02d" % [minutes, seconds]


func _idle_start_hint() -> String:
	return _txt("« ГОТОВИЙ ДО СТАРТУ — НАТИСНІТЬ ARM »",
			"« READY FOR LAUNCH — PRESS ARM »")


func _hud_custom_training_target() -> Dictionary:
	return {}


func _hud_training_counts() -> Vector2i:
	return Vector2i(_rings_passed, _rings_total)


func _hud_training_next_pos() -> Vector3:
	if _rings_passed >= 0 and _rings_passed < _training_rings.size():
		var r := _training_rings[_rings_passed]
		if r != null and is_instance_valid(r) and r.visible:
			return r.global_position
	return Vector3.ZERO


func _reset_custom_training_course() -> void:
	pass


func _update_nav_marker() -> void:
	if _nav_marker == null:
		return
	var drone := _get_perf_drone() as Drone
	if drone == null:
		if not _nav_marker.text.is_empty():
			_nav_marker.text = ""
		_nav_marker.visible = false
		return
	if not _mission_started:
		var idle_text := _idle_start_hint()
		if is_operator_launch_active() or (is_instance_valid(_hud_message) and _hud_message.visible and not _hud_message.text.is_empty()):
			idle_text = ""
		if _nav_marker.text != idle_text:
			_nav_marker.text = idle_text
			_nav_marker.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		_nav_marker.visible = not _nav_marker.text.is_empty()
		return
	if _mission_finished:
		if not _nav_marker.text.is_empty():
			_nav_marker.text = ""
		_nav_marker.visible = false
		return

	var target_pos := Vector3.ZERO
	var target_found := false
	var target_label := ""

	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			if _flight_school != null:
				var info: Dictionary = _flight_school.get_current_target_info()
				if info.has("pos") and info["pos"] != Vector3.ZERO:
					target_pos = info["pos"]
					target_found = true
					target_label = str(info.get("label", _txt("ЦІЛЬ", "TARGET")))
		Global.PlayMode.TRAINING:
			if _combat_training != null and is_instance_valid(_combat_training):
				var ct_info: Dictionary = _combat_training.get_target_info()
				if ct_info.has("pos"):
					target_pos = ct_info["pos"]
					target_found = true
					target_label = str(ct_info.get("label", _txt("ЦІЛЬ", "TARGET")))
			if not target_found:
				var custom_info := _hud_custom_training_target()
				if not custom_info.is_empty() and custom_info.has("pos"):
					target_pos = custom_info["pos"]
					target_found = true
					target_label = str(custom_info.get("label", _txt("ВОРОТА", "GATE")))
			if not target_found and _rings_passed >= 0 and _rings_passed < _training_rings.size():
				var r := _training_rings[_rings_passed]
				if r != null and is_instance_valid(r) and r.visible:
					target_pos = r.global_position
					target_found = true
					target_label = "%s %d/%d" % [_txt("ВОРОТА", "GATE"), _rings_passed + 1, _rings_total]
		_:
			var special_info := get_special_objective_info()
			if not special_info.is_empty() and special_info.has("pos"):
				target_pos = special_info["pos"]
				target_found = true
				target_label = str(special_info.get("label", _txt("ЦІЛЬ", "TARGET")))
				if bool(special_info.get("show_progress", true)):
					target_label += " %d%%" % int(float(special_info.get("progress", 0.0)) * 100.0)
			else:
				var phase_info := get_mission_phase_info()
				if not phase_info.is_empty() and phase_info.has("pos"):
					target_pos = phase_info["pos"]
					target_found = true
					target_label = "%s %d%%" % [str(phase_info.get("label", _txt("ЦІЛЬ", "TARGET"))),
							int(float(phase_info.get("progress", 0.0)) * 100.0)]
				else:
					var min_d := 1e9
					var best_t: Node3D = null
					for t in get_tree().get_nodes_in_group("primary_combat_target"):
						if is_instance_valid(t) and t.visible and t.get("is_destroyed") != true:
							var d := drone.global_position.distance_to(t.global_position)
							if d < min_d:
								min_d = d
								best_t = t
					if best_t == null:
						for t in get_tree().get_nodes_in_group("combat_target"):
							if is_instance_valid(t) and t.visible and t.get("is_destroyed") != true:
								var d := drone.global_position.distance_to(t.global_position)
								if d < min_d:
									min_d = d
									best_t = t
					if best_t != null:
						target_pos = best_t.global_position
						target_found = true
						target_label = _txt("УДАР", "STRIKE") if not phase_info.is_empty() else _txt("ЦІЛЬ", "TARGET")

	if not target_found:
		_nav_marker.text = ""
		_nav_marker.visible = false
		return

	var dist := drone.global_position.distance_to(target_pos)
	var local_tgt := drone.global_transform.affine_inverse() * target_pos
	var angle := atan2(local_tgt.x, -local_tgt.z)
	var deg := rad_to_deg(angle)

	var dir_arrow := "▲"
	var dir_text := _txt("ПРЯМО", "AHEAD")
	if deg > 120.0 or deg < -120.0:
		dir_arrow = "▼"
		dir_text = _txt("ПОЗАДУ", "BEHIND")
	elif deg > 65.0:
		dir_arrow = "►"
		dir_text = _txt("ПРАВОРУЧ", "RIGHT")
	elif deg > 20.0:
		dir_arrow = "▲►"
		dir_text = _txt("ПРАВОРУЧ", "RIGHT")
	elif deg < -65.0:
		dir_arrow = "◄"
		dir_text = _txt("ЛІВОРУЧ", "LEFT")
	elif deg < -20.0:
		dir_arrow = "◄▲"
		dir_text = _txt("ЛІВОРУЧ", "LEFT")

	var alt_diff := target_pos.y - drone.global_position.y
	var alt_hint := ""
	var unit_m := _txt("м", "m")
	if alt_diff > 8.0:
		alt_hint = " [↑ +%d%s]" % [int(alt_diff), unit_m]
	elif alt_diff < -8.0:
		alt_hint = " [↓ %d%s]" % [int(alt_diff), unit_m]

	_nav_marker.text = "%s  %s: %s  %d%s%s" % [
		dir_arrow, target_label, dir_text, int(dist), unit_m, alt_hint
	]
	_nav_marker.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_nav_marker.visible = true


func _process(delta: float) -> void:
	if not is_level_ready:
		return
	if _crash_cam_active:
		_update_crash_camera(delta)
	var bloom_now := 0.0
	if _weapon_controller != null and _weapon_controller.has_method("get_crosshair_bloom"):
		bloom_now = float(_weapon_controller.call("get_crosshair_bloom"))
	if _weapon_hit_timer > 0.0 or bloom_now > 0.01:
		if _weapon_hit_timer > 0.0:
			_weapon_hit_timer = maxf(_weapon_hit_timer - delta, 0.0)
		if _weapon_reticle != null and is_instance_valid(_weapon_reticle):
			_weapon_reticle.queue_redraw()
	if _bomb_cooldown > 0.0:
		_bomb_cooldown = maxf(_bomb_cooldown - delta, 0.0)
	if _mission_started and not _mission_finished and not _victory_scheduled and not is_operator_launch_active():
		_mission_time += delta
		if Global.play_mode == Global.PlayMode.COMBAT and not _kamikaze_wave_triggered:
			_maybe_trigger_kamikaze_wave()
		# A freestyle ghost should exist even if the full 24-gate course is
		# still too hard: after a decent partial run, bank it as "my ghost".
		if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training \
				and not _freestyle_ghost_saved_once and not _freestyle_ring_specs.is_empty() \
				and _mission_time >= 45.0 and _rings_passed >= 6:
			_freestyle_ghost_saved_once = true
			_save_training_ghost()
			_set_flash(_txt("ПРИВИД ЗБЕРЕЖЕНО", "GHOST SAVED"))
		var combat_time_limit: float = Global.get_difficulty_time_limit()
		if Global.play_mode == Global.PlayMode.COMBAT \
				and _mission_time >= combat_time_limit:
			_finish_mission(_txt("ЧАС ВИЙШОВ — ЗАВДАННЯ НЕ ВИКОНАНО", "TIME EXPIRED — MISSION FAILED"), true)
		_update_mission_phases(delta)
		if Global.special_mission > 0:
			_update_special_mission(delta)
		if _radio_beat_02_fallback_timer > 0.0 and not _radio_beat_02_sent:
			_radio_beat_02_fallback_timer -= delta
			if _radio_beat_02_fallback_timer <= 0.0:
				_radio_beat_02_sent = true
				_play_radio_callout(
					_txt("Борт-01, я Штаб. Координати підтверджено, поправка на вітер східний. Роботу дозволяю. Кінець зв'язку.",
						"Flight-01, HQ copies. Coordinates confirmed, adjust for east crosswind. Cleared hot. Out."),
					false, "02")
	_update_bomb_drop_camera()
	_update_fpv_camera_fx(delta)
	_update_fpv_prop_blur()
	_update_training_ghost(delta)
	# The OSD is shaped by the text server.  Refreshing formatted strings at
	# 120 Hz burns CPU for readouts that only change once a second or on a hit;
	# 12 Hz matches the refresh of a real Betaflight OSD.
	_hud_tick -= delta
	if _hud_tick <= 0.0:
		_hud_tick = 0.060
		var kc_live := _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active()
		if _pending_combat_complete and not _mission_finished and not _victory_scheduled and not kc_live:
			_pending_combat_complete = false
			_check_combat_mission_complete()
		elif _pending_airframe_fail and not _mission_finished and not _victory_scheduled and not kc_live:
			_resolve_airframe_exhausted()
		if _telem_left != null:
			_telem_left.visible = not kc_live
		if _telem_right != null:
			_telem_right.visible = not kc_live
		_update_hud()
		if _elrs_status_label != null:
			var next_elrs: String = str(ElrsWifiInput.get_display_status(_is_en()).get("text", ElrsWifiInput.status_text)) \
					if ElrsWifiInput.has_method("get_display_status") else ElrsWifiInput.status_text
			if not ElrsWifiInput.is_stream_active() and BluetoothControllerInput != null and BluetoothControllerInput.is_active():
				next_elrs = str(BluetoothControllerInput.get_display_status(_is_en()).get("text", BluetoothControllerInput.status_text))
			if _touch_controls != null \
					and (_touch_controls.get("enabled") == true) \
					and (_touch_controls.get("touch_mode") == true):
				next_elrs = "СЕНСОРНЕ КЕРУВАННЯ" if not _is_en() else "TOUCH CONTROLS"
			if next_elrs != _elrs_status_last_text:
				_elrs_status_last_text = next_elrs
				_elrs_status_label.text = next_elrs
				_elrs_status_label.visible = not next_elrs.is_empty()
				_elrs_status_timer = 2.5
			elif _elrs_status_timer > 0.0:
				_elrs_status_timer = maxf(_elrs_status_timer - 0.083, 0.0)
				if _elrs_status_timer <= 0.0:
					_elrs_status_label.visible = false
	_update_audio_mix(delta)
	_update_audio_priority(delta)
	_update_rain_audio(delta)
	var weather_drone := _get_perf_drone()
	if weather_drone != null:
		if _rain != null and _rain.visible:
			_rain.global_position = weather_drone.global_position + Vector3(0.0, 3.5, 0.0)
			_rain.global_rotation = Vector3.ZERO
		if _dust != null and _dust.visible:
			_dust.global_position = weather_drone.global_position
			_dust.global_rotation = Vector3.ZERO
	_update_threats(delta)
	if Global.play_mode == Global.PlayMode.TRAINING:
		_update_training_ring_highlight(delta)
	_nav_tick -= delta
	if _nav_tick <= 0.0:
		_nav_tick = 0.066
		_update_nav_marker()
	_update_telemetry(delta)
	# Safety net: if a menu transition leaves the flight HUD hidden while the
	# game is live, restore it on the next frame.  Pause/results/clean-shot
	# intentionally hide it only while paused or with _osd_visible=false.
	if _hud != null and _osd_visible and not get_tree().paused and not _hud.visible \
			and not is_operator_launch_active():
		_hud.visible = true
	if _kill_streak > 0:
		_kill_streak_timer -= delta
		if _kill_streak_timer <= 0.0:
			_kill_streak = 0
	if _flight_school != null and is_instance_valid(_flight_school):
		_flight_school.update_flight_school(delta)

	# Storm Thunder & Lightning simulation
	if _weather == 2:
		_thunder_timer -= delta
		if _thunder_timer <= 0.0:
			_thunder_timer = randf_range(14.0, 26.0)
			_lightning_flash_timer = randf_range(0.10, 0.25)
			var d_node := get_node_or_null("Drone") as Node3D
			var thunder_pos := d_node.global_position if d_node != null else Vector3.ZERO
			thunder_pos += Vector3(randf_range(-140, 140), randf_range(110, 220), randf_range(-140, 140))
			CombatSfxScript.play_thunder(self, thunder_pos, 8.0)
			_route_last_sfx_bus(&"Combat")

	if _lightning_flash_timer > 0.0:
		_lightning_flash_timer -= delta
		if _lightning_light != null:
			_lightning_light.light_energy = _sun_light_energy_default * 3.5
	elif _lightning_light != null and _weather == 2:
		_lightning_light.light_energy = _sun_light_energy_default * 0.35
	if _stick_overlay != null and _stick_overlay.visible:
		_stick_overlay.set_sticks(_read_left_stick(), _read_right_stick())
	if _diag != null and _diag_on:
		_diag.visible = true
		_diag_accum += delta
		if _diag_accum >= 0.10:
			_diag_accum = 0.0
			var next_d := _diag_text()
			if next_d != _last_diag_text:
				_last_diag_text = next_d
				_diag.text = next_d
	# Propellers are animated by Drone._process from the real motor RPM.
	# Animating them here as well rotated every pivot twice per frame.


## Frame-based QA flight test (no timers, cannot hang): arms, applies throttle
## and prints the altitude every 30 frames. Enabled with DRONE_DIAG=1.
func _physics_process(delta: float) -> void:
	if not is_level_ready:
		return
	_update_wind_simulation(delta)
	_poll_payload_switch_edges()
	if is_operator_launch_active():
		return
	if OS.has_environment("DRONE_PROBE") and Engine.get_physics_frames() == 30:
		var probe_world := get_world_3d()
		var probe_space: PhysicsDirectSpaceState3D = probe_world.direct_space_state if probe_world != null else null
		for zz in range(-300, 500, 50):
			var row := ""
			for xx in range(-300, 301, 50):
				var q := PhysicsRayQueryParameters3D.create(Vector3(xx, 400, zz), Vector3(xx, -200, zz))
				q.collision_mask = 1
				var h: Dictionary = probe_space.intersect_ray(q) if probe_space != null else {}
				row += " %s:%.1f" % [str(h["collider"].name).substr(0, 10) if not h.is_empty() else "-", h["position"].y if not h.is_empty() else 0.0]
			print("PROBE z=%d: %s" % [zz, row])
	# Active safety guard: catch drone only if it falls completely off the map into the void (Y < -25m)
	var drone_body := _get_perf_drone()
	if drone_body != null and is_instance_valid(drone_body):
		# Position-derived closing speed survives the contact solver zeroing the
		# rigid-body velocity on the very frame a wall/terrain is hit.
		var prev_step_pos := _drone_prev_pos
		var step_speed := drone_body.global_position.distance_to(prev_step_pos) \
				/ maxf(delta, 0.0001)
		_drone_last_speed = clampf(step_speed, 0.0, 80.0)
		_drone_prev_pos = drone_body.global_position
		if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training \
				and _mission_started and not _mission_finished \
				and _rings_passed < _training_rings.size():
			_check_freestyle_gate_sweep(prev_step_pos, drone_body)
		# Keep a short peak memory.  The contact signal is emitted after the
		# solver has already zeroed the body velocity, so the instantaneous
		# value at that moment is not the closing speed.
		_drone_peak_speed = maxf(_drone_peak_speed - 30.0 * delta, _drone_last_speed)
		var floor_limit: float = -25.0
		if drone_body.global_position.y < floor_limit:
			var safe_y := _find_ground_y(drone_body.global_position.x, drone_body.global_position.z) + 1.2
			drone_body.global_position.y = maxf(safe_y, 2.0)
			drone_body.linear_velocity = Vector3.ZERO
			drone_body.angular_velocity = Vector3.ZERO
		# Compact arena perimeter barrier (MAP_FLIGHT_BOUND = 182 m)
		_perimeter_warn_timer = maxf(_perimeter_warn_timer - delta, 0.0)
		var px := drone_body.global_position.x
		var pz := drone_body.global_position.z
		var soft_bound := MAP_FLIGHT_BOUND - 16.0
		if (absf(px) > soft_bound or absf(pz) > soft_bound) and _perimeter_warn_timer <= 0.0:
			_perimeter_warn_timer = 2.4
			_set_flash(_txt("МЕЖА ЗОНИ ПОЛЬОТІВ — ПОВЕРТАЙТЕСЬ",
					"FLIGHT PERIMETER — TURN BACK"))
		if absf(px) > MAP_FLIGHT_BOUND or absf(pz) > MAP_FLIGHT_BOUND:
			var clamped_pos := drone_body.global_position
			var vel := drone_body.linear_velocity
			if absf(clamped_pos.x) > MAP_FLIGHT_BOUND:
				clamped_pos.x = clampf(clamped_pos.x, -(MAP_FLIGHT_BOUND - 0.8), MAP_FLIGHT_BOUND - 0.8)
				if signf(vel.x) == signf(px):
					vel.x = -vel.x * 0.35
			if absf(clamped_pos.z) > MAP_FLIGHT_BOUND:
				clamped_pos.z = clampf(clamped_pos.z, -(MAP_FLIGHT_BOUND - 0.8), MAP_FLIGHT_BOUND - 0.8)
				if signf(vel.z) == signf(pz):
					vel.z = -vel.z * 0.35
			drone_body.global_position = clamped_pos
			drone_body.linear_velocity = vel
	_enforce_ground_clearance(delta)

	# QA hook: drop the drone 5 m under the terrain and verify that the guard
	# restores it.  Only runs when DRONE_GROUND_GUARD_TEST is set.
	if OS.has_environment("DRONE_GROUND_GUARD_TEST") and not frontline_map.is_empty():
		var gf := Engine.get_physics_frames()
		if gf == 90:
			var dtest := get_node_or_null("Drone") as Drone
			if dtest != null:
				var pp := dtest.global_position
				dtest.global_position = Vector3(pp.x,
						_terrain_height_at(pp.x, pp.z) - 5.0,
						pp.z)
		elif gf == 150:
			var dcheck := get_node_or_null("Drone") as Drone
			if dcheck != null:
				var gy := _terrain_height_at(
						dcheck.global_position.x, dcheck.global_position.z)
				print("[GUARD] y=%.2f ground=%.2f %s" % [dcheck.global_position.y, gy,
						"PASS" if dcheck.global_position.y >= gy - 1.0 else "FAIL"])
			get_tree().quit()

	if _test_frames < 0:
		return
	_test_frames += 1
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var radio := get_node_or_null("RadioController")
	var use_radio := OS.has_environment("DRONE_DIAG_RADIO")
	if _test_frames == 5:
		_place_drone_over_ground()
	if _test_frames == 8:
		if radio != null and not use_radio:
			radio.set_physics_process(false)
	if _test_frames == 10:
		var space := InputEventKey.new()
		space.keycode = KEY_SPACE
		space.physical_keycode = KEY_SPACE
		space.pressed = true
		Input.parse_input_event(space)
	if _test_frames == 12:
		d.flight_controller.change_flight_mode(FlightController.FlightMode.RATE)
		_test_y0 = d.global_position.y
		_test_max = _test_y0
		if radio != null and use_radio:
			radio.test_throttle = 0.55
	if _test_frames >= 12:
		if not use_radio:
			d.flight_controller.input = [0.55, 0.0, 0.0, 0.0]
		_test_max = maxf(_test_max, d.global_position.y)
	if _test_frames >= 12 and _test_frames % 30 == 0:
		var rpm := 0.0
		var rt := 0.0
		if not d.motors.is_empty():
			rpm = d.motors[0].get_rpm()
			rt = d.motors[0].get_rpm_target()
		var tt := -1.0
		if radio != null:
			tt = (float(radio.get("test_throttle")) if radio.get("test_throttle") != null else 0.0)
		print("[DIAG] f=", _test_frames, " armed=", d.flight_controller.state_armed,
				" mode=", d.flight_controller.flight_mode,
				" in0=", roundf(float(d.flight_controller.input[0]) * 100.0) / 100.0,
				" rpm=", roundf(rpm), " target=", roundf(rt),
				" tt=", roundf(tt * 100.0) / 100.0,
				" y=", roundf(d.global_position.y * 100.0) / 100.0,
				" vy=", roundf(d.linear_velocity.y * 100.0) / 100.0)
	if _test_frames >= 165:
		var rise := _test_max - _test_y0
		print("[DIAG] rise=", roundf(rise * 100.0) / 100.0, " ",
				"FLY-OK" if rise > 0.5 else "NO-LIFT")
		get_tree().quit()


## Keeps the drone above the analytic surface of the front-line terrain.
##
## The collision audit already reports zero ray misses, but a fast dive can hit
## a concave-chunk seam between two physics ticks and tunnel through for a
## frame.  `height_at()` is the exact same height field the mesh and the
## collision chunks are generated from, so the guard can restore the drone to
## the surface without ever guessing.
func _enforce_ground_clearance(delta: float) -> void:
	if frontline_map.is_empty():
		return
	var drone_body := get_node_or_null("Drone") as Drone
	if drone_body == null or not is_instance_valid(drone_body):
		return
	var p := drone_body.global_position
	if frontline_map == "oilrig":
		if not drone_body.freeze and p.y <= 0.25:
			_trigger_water_crash(drone_body)
		return
	if frontline_map == "lis_forest_freestyle":
		if not drone_body.freeze and p.y <= FrontlineTerrainScript.FOREST_WATER_Y + 0.15 \
				and FrontlineTerrainScript.forest_is_water(p.x, p.z, p.y):
			_trigger_water_crash(drone_body)
			return
		if p.y < -13.5:
			drone_body.global_position = Vector3(p.x, -13.0, p.z)
			if drone_body.linear_velocity.y < 0.0:
				drone_body.linear_velocity.y = 0.0
		return
	if frontline_map == "ruins":
		if p.y < -0.25:
			drone_body.global_position = Vector3(p.x, 0.25, p.z)
			if drone_body.linear_velocity.y < 0.0:
				drone_body.linear_velocity.y = 0.0
		return
	# Outside the 1024 m clipmap the analytic field is still defined, so the
	# guard also catches a drone that escaped past the terrain edge.
	var gy := maxf(FrontlineTerrainScript.height_at(frontline_map, p.x, p.z),
			FrontlineTerrainScript.mesh_surface_height(frontline_map, p.x, p.z))
	# The lake/river bed is below the water mesh: the surface is the real floor,
	# so a drone can never sink under the water.
	var wl := FrontlineTerrainScript.water_level(frontline_map)
	if wl > -100.0 and not drone_body.freeze and _spawn_is_wet(p.x, p.z, gy) and p.y <= wl + 0.42:
		_water_crash_timer += delta
		if _water_crash_timer >= 0.20:
			_water_crash_timer = 0.0
			_trigger_water_crash(drone_body)
	else:
		_water_crash_timer = 0.0
	gy = maxf(gy, wl + 0.35)
	if p.y >= gy + 0.08:
		return
	drone_body.global_position = Vector3(p.x, gy + 0.22, p.z)
	if drone_body.linear_velocity.y < 0.0:
		drone_body.linear_velocity.y = 0.0


func _trigger_water_crash(drone_body: Drone) -> void:
	if drone_body == null or not is_instance_valid(drone_body):
		return
	if (drone_body.get("_crash_emitted") == true):
		return
	drone_body.call("_trigger_crash", "WATER_IMPACT")


func _diag_text() -> String:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return "немає дрона"
	var thr := 0.0
	if d.flight_controller.input.size() > 0:
		thr = float(d.flight_controller.input[0])
	var rpm := 0.0
	if not d.motors.is_empty():
		rpm = d.motors[0].get_rpm()
	var radio := get_node_or_null("RadioController")
	var pad := "—"
	var sign_txt := "—"
	if radio != null:
		var dev: int = (int(radio.get("_device")) if radio.get("_device") != null else 0)
		if dev >= 0:
			pad = Input.get_joy_name(dev)
		sign_txt = "%.2f" % (float(radio.get("_throttle_sign")) if radio.get("_throttle_sign") != null else 0.0)
	return ("ДВИГУНИ: %s\nГАЗ(вхід): %d%%\nМОТОР: %d об/хв\nВИСОТА: %.1f м   VY: %+.1f\n"
			+ "ПУЛЬТ: %s   знак газу: %s") % [
			"ТАК" if d.flight_controller.state_armed else "НІ",
			int(thr * 100.0), int(rpm), d.global_position.y, d.linear_velocity.y,
			pad, sign_txt]


func _read_left_stick() -> Vector2:
	var drone := get_node_or_null("Drone")
	if drone != null and drone.get("flight_controller") != null and drone.flight_controller.input.size() >= 4:
		var thr: float = clampf(float(drone.flight_controller.input[0]), 0.0, 1.0) * 2.0 - 1.0
		var yaw: float = clampf(float(drone.flight_controller.input[1]), -1.0, 1.0)
		return Vector2(yaw, thr)
	
	var yaw := _stick_channel("yaw", "yaw_right", "yaw_left")
	var thr := 0.0
	if Input.is_key_pressed(KEY_W):
		thr = 1.0
	elif Input.is_key_pressed(KEY_S):
		thr = -1.0
	else:
		var radio := get_node_or_null("RadioController")
		if radio != null and radio.has_method("_radio_throttle"):
			var p: float = radio.call("_radio_throttle")
			if p >= 0.0:
				thr = p * 2.0 - 1.0
			else:
				thr = Input.get_action_strength("throttle_up") - Input.get_action_strength("throttle_down")
		else:
			thr = Input.get_action_strength("throttle_up") - Input.get_action_strength("throttle_down")
	return Vector2(yaw, thr)


func _read_right_stick() -> Vector2:
	var drone := get_node_or_null("Drone")
	if drone != null and drone.get("flight_controller") != null and drone.flight_controller.input.size() >= 4:
		var roll: float = clampf(float(drone.flight_controller.input[2]), -1.0, 1.0)
		# flight_controller.input[3] is pitch: -1.0 is forward/stick UP, +1.0 is backward/stick DOWN.
		# StickOverlay expects y-up (+1.0 is stick UP), so we negate pitch:
		var pitch: float = -clampf(float(drone.flight_controller.input[3]), -1.0, 1.0)
		return Vector2(roll, pitch)

	var roll := _stick_channel("roll", "roll_right", "roll_left")
	var pitch := _stick_channel("pitch", "pitch_up", "pitch_down")
	return Vector2(roll, pitch)


## The stick monitor mirrors the pilot's physical stick (calibrated but before
## the manual "invert channel" option), so it never flips when a channel is
## reversed for flight.  InputMap actions remain the keyboard fallback.
func _stick_channel(channel: String, positive_action: String, negative_action: String) -> float:
	var wifi := get_node_or_null("/root/ElrsWifiInput")
	var wifi_live: bool = wifi != null and (
			bool(wifi.call("is_stream_active")) if wifi.has_method("is_stream_active")
			else (wifi.get("valid") == true))
	if wifi_live:
		match channel:
			"yaw": return float(wifi.yaw())
			"roll": return float(wifi.roll())
			"pitch": return -float(wifi.pitch())
			"throttle": return float(wifi.throttle()) * 2.0 - 1.0
	var value := Controls.physical_channel_value(channel)
	if is_nan(value):
		value = Input.get_action_strength(positive_action) \
				- Input.get_action_strength(negative_action)
	return clampf(value, -1.0, 1.0)


func _set_hud_label_text(next_text: String) -> void:
	if _hud_label != null and _hud_label.text != next_text:
		_hud_label.text = next_text
		var hud_lines := next_text.count("\n") + 1
		if hud_lines != _last_hud_label_lines:
			_last_hud_label_lines = hud_lines
			_queue_hud_reflow()


func _update_hud() -> void:
	if _hud_label == null:
		return
	# Compact three-line OSD: the old five-line block covered a large part of
	# the left edge and duplicated information already shown top-right.
	var short_name := DroneCatalog.get_drone_name(Global.drone_preset)
	var ready_word := _txt("ГОТОВИЙ", "READY")
	match Global.play_mode:
		Global.PlayMode.TUTORIAL:
			var time_str: String = _format_time(_mission_time) if _mission_started else ready_word
			var cur_step_name := _txt("УВІМКНЕННЯ ДВИГУНІВ", "ARMING MOTORS")
			var module_txt := "%s 1/10" % _txt("МОДУЛЬ", "MODULE")
			if _flight_school != null:
				var d_step: Dictionary = FlightSchool.STEP_DATA.get(_flight_school.current_step, {})
				cur_step_name = str(d_step.get("title", ""))
				module_txt = "%s %d/%d" % [
						_txt("МОДУЛЬ", "MODULE"),
						mini(_flight_school.current_step + 1, FlightSchool.TOTAL_MODULES),
						FlightSchool.TOTAL_MODULES]
			_set_hud_label_text("%s · %s\n%s\n%s" % [
					short_name, time_str, module_txt, cur_step_name])
		Global.PlayMode.TRAINING:
			var time_str: String = _format_time(_mission_time) if _mission_started else ready_word
			if _combat_training != null and is_instance_valid(_combat_training):
				_set_hud_label_text("%s\n%s · %s\n%s" % [
						short_name, time_str, _txt("ТРЕНУВАННЯ", "TRAINING"),
						_combat_training.get_status_line()])
			else:
				var counts := _hud_training_counts()
				var dist_text := ""
				var flyer := _get_perf_drone()
				var next_pos := _hud_training_next_pos()
				if flyer != null and next_pos != Vector3.ZERO:
					dist_text = " · %dm" % int(flyer.global_position.distance_to(next_pos))
				if counts.y <= 0:
					_set_hud_label_text("%s\n%s · %d" % [short_name, time_str, _score])
				else:
					_set_hud_label_text("%s\n%s · %s %d/%d · %d%s" % [
							short_name, time_str, _txt("ВОРОТА", "GATES"),
							counts.x, counts.y, _score, dist_text])
		_:
			var combat_time_limit: float = Global.get_difficulty_time_limit()
			var time_left := maxf(0.0, combat_time_limit - _mission_time)
			var time_str: String = _format_countdown(time_left) if _mission_started else ready_word
			var spec := MissionCatalog.get_spec(Global.play_mode, Global.combat_mission, Global.special_mission,
					frontline_map, MenuUI.is_english(), Global.difficulty)
			if Global.special_mission > 0:
				var sdetail := ""
				var st_step := "1/1"
				match Global.special_mission:
					1:
						sdetail = "%s %d/%d" % [
							_txt("ЗОНИ", "ZONES"), _special_index, _special_zones.size()]
						st_step = "%d/3" % clampi(_special_index + 1, 1, 3)
					2:
						sdetail = _txt("СУПРОВІД КОЛОНИ", "CONVOY ESCORT")
					3:
						sdetail = "%s %d/1 · %s %d/1" % [
							_txt("ПІЛОТ", "PILOT"), 1 if _special_index > 0 else 0,
							_txt("БАЗА", "BASE"), 1 if _special_index > 1 else 0]
						st_step = "2/2" if _special_index > 0 else "1/2"
					4:
						sdetail = "%s %d/2" % [_txt("ВАНТАЖ", "CARGO"), _special_index]
						st_step = "2/2" if _special_index > 0 else "1/2"
					11:
						sdetail = _txt("СУПРОВІД 2 КОЛОН", "DUAL CONVOY")
					13:
						sdetail = "%s %d/1 · %s %d/1" % [
							_txt("ЕКІПАЖ", "CREW"), 1 if _special_index > 0 else 0,
							_txt("БАЗА", "BASE"), 1 if _special_index > 1 else 0]
						st_step = "2/2" if _special_index > 0 else "1/2"
					14:
						sdetail = _recon_strike_chain.get_hud_status(MenuUI.is_english()) \
								if (_recon_strike_chain != null and is_instance_valid(_recon_strike_chain)) \
								else _txt("РОЗВІДКА → УДАР", "RECON -> STRIKE")
						st_step = "2/2" if (_recon_strike_chain != null and _recon_strike_chain.phase >= 2) else "1/2"
					_:
						sdetail = "%s %d/%d" % [
							_txt("ЦІЛІ", "TARGETS"), _mission_targets_destroyed, _mission_targets_total]
						if Global.special_mission == 10:
							sdetail += _txt(" · ПРОРИВИ %d/%d", " · BREACHES %d/%d") % [_intercept_leaks, MISSILE_MAX_LEAKS]
				var craft_tag := (" · %s %d/%d" % [_txt("БОРТ", "CRAFT"), _sortie_airframes_left, _sortie_airframes_total]) if _airframes_limited() else ""
				_set_hud_label_text("%s · %s %s\n%s\n%s%s" % [
					str(spec.get("code", "OP")), _txt("ЕТАП", "STG"), st_step,
					sdetail, time_str, craft_tag])
				return
			var detail := _txt("ЗНИЩЕНО ЦІЛЕЙ", "TARGETS DESTROYED")
			var craft_info := (" · %s %d/%d" % [_txt("БОРТ", "CRAFT"), _sortie_airframes_left, _sortie_airframes_total]) if _airframes_limited() else ""
			_set_hud_label_text("%s · %s · %s\n%s (%d/%d)\n%s%s" % [
				str(spec.get("code", "TAC-%02d" % Global.combat_mission)), _mission_phase_name(), Global.get_difficulty_name(),
				detail, _mission_targets_destroyed, _mission_targets_total, time_str, craft_info])


func _handle_cycle_video_mode() -> void:
	var video_overlay := get_node_or_null("FPVOverlay")
	if video_overlay != null and video_overlay.has_method("set_user_visible"):
		video_overlay.call("set_user_visible", true)
	var mode := Graphics.cycle_fpv_video_mode()
	_set_flash(_txt("ВІДЕО: %s", "VIDEO: %s") % Graphics.fpv_video_mode_name(mode))


func _input(event: InputEvent) -> void:
	if BluetoothControllerInput != null and BluetoothControllerInput.consumes_raw_event(event):
		return
	if _kill_cam != null and is_instance_valid(_kill_cam) and _kill_cam.is_active():
		return
	if _chain_brief != null and _chain_brief.visible:
		# The chain briefing is a modal UI; do not arm, pause, drop or change
		# vision while the player is reading it.
		return
	if is_operator_launch_active():
		if event.is_action("pause_menu") and event.is_pressed() and not event.is_echo():
			var op_tree := get_tree()
			if op_tree != null and not op_tree.paused and pause_menu != null:
				op_tree.paused = true
				if pause_menu.has_method("show_menu"):
					pause_menu.show_menu(true)
				else:
					pause_menu.visible = true
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			elif pause_menu != null and pause_menu.visible and pause_menu.can_resume:
				pause_menu.emit_signal("resumed")
		return
	super._input(event)
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and _has_bomb_sight():
		if event.keycode == KEY_T:
			var want_hot := _vision_mode != VisionMode.FLIR_WHITE_HOT
			_vision_mode = VisionMode.FLIR_WHITE_HOT if want_hot else VisionMode.NORMAL
			_apply_vision_mode()
			if _bomb_sight != null:
				_bomb_sight.set_thermal(want_hot)
			get_viewport().set_input_as_handled()
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and event.keycode == KEY_F1:
		_diag_on = not _diag_on
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and event.keycode == KEY_F2:
		_capture_player_screenshot()
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		if event.keycode == KEY_N:
			toggle_bomb_drop_camera()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Z:
			toggle_bomb_cam_zoom()
			get_viewport().set_input_as_handled()
	if event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and event.keycode == KEY_F3:
		var next_q := (QualityManagerScript.get_active_level() + 1) % 3
		Graphics.apply_quality_preset(next_q)
		Graphics.save_graphics_settings()
		var quality_ua: String = ["НИЗЬКА", "СЕРЕДНЯ", "ВИСОКА"][clampi(next_q, 0, 2)]
		var quality_en: String = ["LOW", "MEDIUM", "HIGH"][clampi(next_q, 0, 2)]
		_set_flash(_txt("ГРАФІКА: %s", "GRAPHICS: %s")
				% _txt(quality_ua, quality_en))
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		if event.keycode == KEY_F4:
			cycle_vision_mode()
		elif event.keycode == KEY_F5:
			var next_w := (_weather + 1) % 5
			GameSettings.hud_config["weather"] = next_w
			GameSettings.save_hud_config()
		elif event.keycode == KEY_F6:
			cycle_time_of_day()
		elif event.keycode == KEY_U:
			trigger_fhss_frequency_hop()
		elif event.keycode == KEY_J:
			_rig_visible = not _rig_visible
			if GameSettings != null:
				GameSettings.hud_config["fpv_rig"] = _rig_visible
				GameSettings.save_hud_config()
			_apply_fpv_rig()
			_set_flash(_txt("FPV-ОБВІС: УВІМК" if _rig_visible else "FPV-ОБВІС: ВИМК",
					"FPV RIG: ON" if _rig_visible else "FPV RIG: OFF"))
		elif event.keycode == KEY_N:
			open_drone_switcher()
			get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_osd"):
		_osd_visible = not _osd_visible
		GameSettings.hud_config["osd"] = _osd_visible
		GameSettings.save_hud_config()
		_apply_osd()
	if event.is_action_pressed("toggle_weather"):
		var next_wt := (_weather + 1) % 5
		GameSettings.hud_config["weather"] = next_wt
		GameSettings.save_hud_config()
	if Controls.is_action_edge(event, "deploy_payload"):
		_payload_axis_drop_prev = true
		_drop_fpv_payload()
		# CombatSystem has a legacy standalone _unhandled_input drop.  Mark the
		# edge handled here, otherwise one G press could release twice.
		get_viewport().set_input_as_handled()
	if Controls.is_action_edge(event, "activate_payload"):
		_payload_axis_trigger_prev = true
		_activate_fpv_payload()
		get_viewport().set_input_as_handled()

	# First-person only: no orbit/chase mouse camera controls.


func _full_test() -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(3.0).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	var ok := true
	var d := get_node_or_null("Drone") as Drone
	print("[FULLTEST] mode=", Global.play_mode, " map_children=", _map_root.get_child_count(),
			" vehicles=", _vehicles.size(), " infantry=", _infantry_units.size(), " drone=", d != null)
	if d == null or not is_instance_valid(d):
		print("[FULLTEST] FAIL no drone")
		tree.quit()
		return
	var targets_count: int = _vehicles.size() + _infantry_units.size() + _mission_targets_total
	var targets_ok: bool = (Global.play_mode != Global.PlayMode.COMBAT) or (targets_count > 0)
	var ft_node := get_node_or_null("FrontlineTerrain")
	var map_ok: bool = (_map_root != null and _map_root.get_child_count() > 0) or (not frontline_map.is_empty() and ft_node != null and ft_node.get_child_count() > 0)
	ok = ok and d != null and map_ok and targets_ok

	# --- settings round-trip ---
	var vol: float = Audio.audio_settings["master_volume"]
	Audio.audio_settings["master_volume"] = 0.5
	Audio.update_master_volume()
	Audio.save_audio_settings()
	Audio.load_audio_settings()
	ok = ok and absf(float(Audio.audio_settings["master_volume"]) - 0.5) < 0.01
	Audio.audio_settings["master_volume"] = vol
	Audio.update_master_volume()
	Audio.save_audio_settings()

	var wind_cfg: bool = bool(GameSettings.hud_config.get("wind_sim", false))
	GameSettings.hud_config["wind_sim"] = not wind_cfg
	GameSettings.save_hud_config()
	GameSettings.load_hud_config()
	ok = ok and bool(GameSettings.hud_config.get("wind_sim", false)) == (not wind_cfg)
	GameSettings.hud_config["wind_sim"] = wind_cfg
	GameSettings.save_hud_config()
	print("[FULLTEST] settings round-trip ok=", ok)

	# --- drone presets really change the model ---
	var mass_before := d.mass
	var test_preset := 1 if Global.drone_preset == 0 else 0
	DroneCatalog.apply_to_drone(d, test_preset)
	await tree.create_timer(0.3).timeout
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	ok = ok and absf(d.mass - mass_before) > 0.05
	print("[FULLTEST] preset mass ", mass_before, " -> ", d.mass)
	DroneCatalog.apply_to_drone(d, Global.drone_preset)

	# --- arm + mission timer ---
	_place_drone_over_ground()
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	var radio := get_node_or_null("RadioController")
	if d.flight_controller != null:
		d.flight_controller.request_arm(true)
	if radio != null:
		radio.set("test_throttle", 0.65)
	await tree.create_timer(0.6).timeout
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	ok = ok and d.flight_controller != null and d.flight_controller.state_armed and _mission_started
	var t0 := _mission_time
	await tree.create_timer(3.0).timeout
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	ok = ok and _mission_time > t0 + 2.0
	print("[FULLTEST] armed=", d.flight_controller != null and d.flight_controller.state_armed, " timer ",
			t0, " -> ", _mission_time)
	if radio != null:
		radio.set("test_throttle", -1.0)

	# --- OSD / rig / weather toggles ---
	_osd_visible = false
	_apply_osd()
	await tree.process_frame
	if not is_inside_tree() or not is_instance_valid(self):
		return
	ok = ok and _hud != null and is_instance_valid(_hud) and not _hud.visible
	_osd_visible = true
	_apply_osd()
	ok = ok and _hud != null and is_instance_valid(_hud) and _hud.visible
	_rig_visible = false
	_apply_fpv_rig()
	await tree.process_frame
	if not is_inside_tree() or not is_instance_valid(self):
		return
	ok = ok and (_fpv_rig == null or not is_instance_valid(_fpv_rig) or not _fpv_rig.visible)
	_rig_visible = true
	_apply_fpv_rig()
	var w0 := _weather
	_weather = (_weather + 1) % 3
	_apply_weather()
	await tree.create_timer(0.2).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	ok = ok and _weather != w0
	print("[FULLTEST] toggles ok=", ok, " weather ", w0, " -> ", _weather)

	# --- payload drop ---
	if _fpv_payload != null and is_instance_valid(_fpv_payload) and _payload_enabled:
		_drop_fpv_payload()
		await tree.create_timer(0.9).timeout
		if not is_inside_tree() or not is_instance_valid(self):
			return
		ok = ok and is_instance_valid(_fpv_payload) and not _fpv_payload.visible
		_reset_fpv_payload()
		ok = ok and is_instance_valid(_fpv_payload) and _fpv_payload.visible
		print("[FULLTEST] payload drop/restore ok")

	# --- mode-specific objective ---
	if Global.play_mode == Global.PlayMode.TRAINING and _rings_total > 0:
		var ring_area: Area3D = null
		if _triggers != null and is_instance_valid(_triggers) and _triggers.get_child_count() > 0:
			ring_area = _triggers.get_child(0) as Area3D
		if ring_area != null:
			var before := _rings_passed
			_on_ring_entered(d, ring_area)
			await tree.create_timer(0.1).timeout
			if not is_inside_tree() or not is_instance_valid(self):
				return
			ok = ok and _rings_passed > before
			print("[FULLTEST] ring passed ", before, " -> ", _rings_passed)
	elif Global.play_mode == Global.PlayMode.COMBAT:
		var combat := get_node_or_null("CombatSystem")
		ok = ok and combat != null
		if _vehicles.size() > 0 and _vehicles[0] != null and is_instance_valid(_vehicles[0]):
			var before_k := int(_kills.get(_vehicles[0].kind, 0))
			_vehicles[0].take_damage(99999.0, _vehicles[0].global_position + Vector3.UP)
			await tree.create_timer(0.2).timeout
			if not is_inside_tree() or not is_instance_valid(self):
				return
			if is_instance_valid(_vehicles[0]):
				ok = ok and int(_kills.get(_vehicles[0].kind, 0)) > before_k
			else:
				ok = false
			print("[FULLTEST] vehicle kill counted")

	print("[FULLTEST] ", "PASS" if ok else "FAIL")
	tree.quit()


func _full_test_placeholder() -> void:
	pass


func _run_autotest() -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(2.0).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	var d := get_node_or_null("Drone") as Drone
	print("[BIGMAP] mode=", Global.play_mode, " ground_y=", _ground_y,
			" drone=", d != null, " vehicles=", _vehicles.size())
	if d == null or not is_instance_valid(d):
		print("[BIGMAP] FAIL no drone")
		tree.quit()
		return
	_place_drone_over_ground()
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	if d.flight_controller != null:
		d.flight_controller.request_arm(true)
	await tree.create_timer(0.5).timeout
	if not is_inside_tree() or not is_instance_valid(self) or not is_instance_valid(d):
		return
	var armed: bool = d.flight_controller != null and bool(d.flight_controller.state_armed)
	print("[BIGMAP] armed=", armed,
			" pos=", d.global_position, " started=", _mission_started)
	if armed and absf(d.global_position.y - _ground_y) < 25.0:
		print("[BIGMAP] PASS big map")
	else:
		print("[BIGMAP] FAIL big map")
	tree.quit()


func _hide_drone_visuals(node: Node) -> void:
	if node == null:
		return
	if node.is_in_group("drone_model"):
		return
	if node is Propeller:
		# Propeller._process re-enables the blur disc every frame while the
		# motors spin, which put big red discs in front of the FPV camera.
		# Freeze its visual state here; the flight model is unaffected.
		var prop := node as Propeller
		prop.suppressed = true
		prop.set_process(false)
		prop.set_visibility(false)
		var disk := prop.get_node_or_null("PropBlurDisk") as VisualInstance3D
		if disk != null:
			disk.visible = false
	if node is VisualInstance3D:
		(node as VisualInstance3D).visible = false
	for child in node.get_children():
		_hide_drone_visuals(child)


func change_camera() -> void:
	if is_catapult_launch_active() and _catapult_launch != null \
			and _catapult_launch.has_method("toggle_camera_view"):
		_catapult_launch.call("toggle_camera_view")
		return
	super.change_camera()
	_refresh_model_visibility()
	var d := get_node_or_null("Drone") as Drone
	if d != null and d.get("hud") is CanvasItem:
		(d.get("hud") as CanvasItem).visible = _osd_visible


func _on_camera_tilt_changed(tilt_deg: float) -> void:
	var clamped := clampf(tilt_deg, GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT) if GameSettings != null \
			else clampf(tilt_deg, -15.0, 45.0)
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null:
		var br: Vector3 = cam.get_meta("base_rot", cam.rotation_degrees) as Vector3
		var next_rot := Vector3(clamped, br.y, br.z)
		cam.set_meta("base_rot", next_rot)
		cam.rotation_degrees = next_rot
	if GameSettings != null:
		GameSettings.set_camera_tilt(Global.drone_preset, clamped, true)
	_apply_quad_ufds_weapon_framing(DroneCatalog.preset(Global.drone_preset), true)
	_set_flash(_txt("« НАХИЛ FPV КАМЕРИ: %d° »  [C / V — РЕГУЛЮВАННЯ]" % int(roundf(clamped)),
			"« FPV CAMERA TILT: %d° »  [C / V — ADJUST]" % int(roundf(clamped))))


## FPV strike aircraft carry the warhead in the airframe.  A hard body contact
## (not a grass/tree-brush graze and never the frozen spawn state) detonates it
## through the same radial explosion path used by the manual F-key command.
func _on_drone_hard_impact(impact_speed: float) -> void:
	if is_operator_launch_active() or is_catapult_launch_active():
		return
	if OS.has_environment("DRONE_KAMIKAZE_TEST"):
		print("[KAMTEST] hard_impact signal speed=", impact_speed,
				" payload_enabled=", _payload_enabled,
				" dropped=", _payload_dropped)
	_try_kamikaze_impact(impact_speed)


func _prop_hud_status() -> String:
	var d := get_node_or_null("Drone")
	if d == null or not d.has_method("get_propeller_states"):
		return ""
	var states: Array = d.call("get_propeller_states")
	var any_dmg := false
	for s in states:
		if int(s) > 0:
			any_dmg = true
			break
	if not any_dmg:
		return ""
	var tags := ["FL", "FR", "BR", "BL"]
	var parts := PackedStringArray()
	for i in range(mini(states.size(), 4)):
		var s := int(states[i])
		var sym := "OK" if s == 0 else ("!" if s == 1 else "✕")
		parts.append("%s:%s" % [tags[i], sym])
	return "\n%s [%s]" % [_txt("ГВИНТИ", "PROPS"), " ".join(parts)]


func _on_drone_propeller_damaged(motor_idx: int, new_state: int, world_pos: Vector3) -> void:
	var broken := new_state >= 2
	CombatSfxScript.play_prop_snap(self, world_pos, broken, -1.0 if broken else -3.5)
	add_camera_trauma(0.42 if broken else 0.20)
	if Haptics != null:
		Haptics.pulse(110 if broken else 55, 0.65 if broken else 0.35, "impact")
	var tags := ["FL", "FR", "BR", "BL"]
	var corner: String = tags[clampi(motor_idx, 0, 3)]
	if broken:
		_set_flash(_txt("ЗЛАМАНО ПРОПЕЛЕР %s — ВТРАТА ТЯГИ!" % corner,
				"PROPELLER %s SHATTERED — THRUST LOSS!" % corner))
	else:
		_set_flash(_txt("ПОШКОДЖЕНО ПРОПЕЛЕР %s!" % corner,
				"PROPELLER %s DAMAGED!" % corner))
	_spawn_prop_debris(world_pos, 4 if broken else 2)


func _spawn_prop_debris(world_pos: Vector3, count: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shard_mesh := BoxMesh.new()
	shard_mesh.size = Vector3(0.055, 0.005, 0.016)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.09, 0.10, 1.0)
	mat.roughness = 0.55
	for i in range(count):
		var shard := MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shard)
		shard.global_position = world_pos + Vector3(randf_range(-0.04, 0.04), 0.01, randf_range(-0.04, 0.04))
		var vel := Vector3(randf_range(-3.2, 3.2), randf_range(0.6, 2.8), randf_range(-3.2, 3.2))
		var tw := shard.create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", shard.global_position + vel * 0.65 + Vector3(0.0, -2.4, 0.0), 0.75)
		tw.tween_property(shard, "rotation_degrees", Vector3(randf_range(-360.0, 360.0), randf_range(-360.0, 360.0), randf_range(-360.0, 360.0)), 0.75)
		tw.chain().tween_callback(shard.queue_free)


## One physics-tick memory of the airframe speed.  The Area3D sensor can report
## a wall/terrain overlap on the same frame the rigid body has already been
## stopped by the contact solver, so the sensor handler compares against this
## value instead of reading a momentary zero.
var _drone_last_speed := 0.0
var _drone_peak_speed := 0.0
var _drone_prev_pos := Vector3.ZERO


## A dedicated warhead contact sensor sits at the nose of strike airframes.
## It reports the first overlap with a static body, hull or vehicle; the same
## speed/armed/airborne guards as the rigid-body hard-impact signal apply, so a
## tree-tip graze, grass or the frozen spawn cannot self-detonate the warhead.
func _setup_warhead_sensor() -> void:
	var drone := get_node_or_null("Drone") as Drone
	if drone == null:
		return
	var old := drone.get_node_or_null("WarheadSensor")
	if old != null:
		drone.remove_child(old)
		old.queue_free()
	var p := DroneCatalog.preset(Global.drone_preset)
	var strike := bool(p.get("kamikaze", false)) and bool(p.get("combat", false))
	if not strike:
		return
	var area := Area3D.new()
	area.name = "WarheadSensor"
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	var model_size := float(p.get("model_size", 0.4))
	sphere.radius = clampf(model_size * 0.42, 0.16, 0.55)
	cs.shape = sphere
	# Keep the sensor at the nose and slightly above the belly so neither the
	# launch cradle nor a grass skid can trigger it at spawn.
	cs.position = Vector3(0.0, 0.08, -minf(model_size * 0.36, 0.8))
	area.add_child(cs)
	drone.add_child(area)
	area.body_entered.connect(_on_warhead_sensor_body_entered)
	# The rigid body's own contact monitor is the second, independent path.
	# Some Godot/Jolt versions do not report static contacts through
	# DirectBodyState.get_contact_count() inside a custom integrator, but the
	# RigidBody3D signal still fires on the first physical contact.
	if not drone.body_entered.is_connected(_on_drone_body_entered):
		drone.body_entered.connect(_on_drone_body_entered)
	if OS.has_environment("DRONE_KAMIKAZE_TEST"):
		print("[KAMTEST] warhead sensor radius=", sphere.radius,
				" at ", cs.position, " monitoring=", area.monitoring)


func _is_combat_target_body(body: Node) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	return body.is_in_group("combat_target") or body.is_in_group("enemy_infantry") \
			or body.is_in_group("aa_gun") or body is Vehicle


## Public bridge used by CombatSystem.  It runs before the legacy crash/target
## handling so a strike airframe produces one authoritative area explosion
## instead of a small "crash" blast plus a second warhead blast.
func try_strike_warhead_contact(body: Node, speed: float) -> bool:
	if is_operator_launch_active():
		return false
	if _has_mounted_weapon():
		return false
	if not _payload_enabled or _payload_dropped or _mission_finished:
		return false
	var p := DroneCatalog.preset(Global.drone_preset)
	var strike := bool(p.get("kamikaze", false)) and bool(p.get("combat", false)) \
			and (not bool(p.get("has_drop", false)) or _ammo_count() > 0)
	var hit_target := _is_combat_target_body(body)
	var min_spd := 2.5 if hit_target else 7.0
	if not strike or speed < min_spd:
		return false
	_try_kamikaze_impact(speed, body)
	return _payload_dropped


func _on_warhead_sensor_body_entered(body: Node) -> void:
	if is_operator_launch_active():
		return
	if body == null or body == self:
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or body == drone:
		return
	if body is not StaticBody3D and body is not RigidBody3D:
		return
	var speed := _contact_speed(drone)
	if OS.has_environment("DRONE_KAMIKAZE_TEST"):
		print("[KAMTEST] sensor entered by ", body.name, " speed=", speed)
	_try_kamikaze_impact(speed, body)


func _contact_speed(drone: Drone) -> float:
	var speed: float = maxf(drone.linear_velocity.length(),
			maxf(_drone_last_speed, _drone_peak_speed))
	var prev = drone.get("_prev_lin_vel")
	if prev is Vector3:
		speed = maxf(speed, (prev as Vector3).length())
	return speed


func _on_drone_body_entered(body: Node) -> void:
	if is_operator_launch_active():
		return
	if body == null:
		return
	if body is not StaticBody3D and body is not RigidBody3D:
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null:
		return
	var speed := _contact_speed(drone)
	if OS.has_environment("DRONE_KAMIKAZE_TEST"):
		print("[KAMTEST] rigid body contact with ", body.name, " speed=", speed)
	_try_kamikaze_impact(speed, body)


func _check_freestyle_gate_sweep(prev_pos: Vector3, drone_body: Drone) -> void:
	if _rings_passed < 0 or _rings_passed >= _training_rings.size():
		return
	var active_ring := _training_rings[_rings_passed]
	if active_ring == null or not is_instance_valid(active_ring) or not active_ring.visible:
		return
	var gate_pos := active_ring.global_position
	var cur_pos := drone_body.global_position
	var radius := maxf(1.85, float(active_ring.get_meta("ring_radius", 4.5)) * 0.90 + 0.45)
	var closest := Geometry3D.get_closest_point_to_segment(gate_pos, prev_pos, cur_pos)
	if closest.distance_squared_to(gate_pos) <= radius * radius:
		_on_ring_entered(drone_body, active_ring)


func _try_kamikaze_impact(impact_speed: float, body: Node = null) -> void:
	var target_hit := _is_combat_target_body(body)
	if is_operator_launch_active() or is_catapult_launch_active():
		return
	if _has_mounted_weapon():
		return
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training \
			and not OS.has_environment("DRONE_KAMIKAZE_TEST"):
		return
	if not _payload_enabled or _payload_dropped or _mission_finished:
		return
	var combat := get_node_or_null("CombatSystem")
	if combat != null and (combat.get("_lost") == true):
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	var strike := bool(p.get("kamikaze", false))
	if not strike:
		strike = bool(p.get("combat", false)) \
				and not bool(p.get("has_drop", false)) \
				and int(p.get("payload", 0)) > 0
	if not strike:
		return
	if bool(p.get("has_drop", false)) and _ammo_count() <= 0:
		return
	# Light contact with a fence, branch or ground bump must not trigger the
	# warhead, while direct impacts against combat targets trigger reliably
	# even at lower final-approach speeds (>= 2.5 m/s).
	var min_spd := 2.5 if target_hit else 7.0
	if impact_speed < min_spd:
		return
	var drone := get_node_or_null("Drone") as Drone
	if drone == null or not drone.flight_controller.state_armed:
		return
	if not (drone.get("_was_airborne") == true):
		return
	_activate_fpv_payload(body if target_hit else null)
	if not _payload_dropped:
		return
	# One authoritative blast: silence CombatSystem's separate crash/target
	# handler for the remainder of this sortie.  It resets on respawn.
	if combat != null and combat.get("_lost") != null:
		combat.set("_lost", true)


func _activate_crash_camera(_reason: String = "") -> void:
	if _crash_cam_active or not is_inside_tree():
		return
	var d := get_node_or_null("Drone") as Drone
	if d == null or not is_instance_valid(d):
		return
	_deactivate_bomb_drop_camera()
	var full_model := d.get_node_or_null("DroneModel") as Node3D
	if full_model != null and is_instance_valid(full_model):
		DroneCatalog.apply_ufds_fpv_visibility(full_model, Global.drone_preset,
				Vector3.ZERO, true, false, _has_mounted_weapon())
	if _crash_smoke_trail == null or not is_instance_valid(_crash_smoke_trail):
		_crash_smoke_trail = DestructionFxScript.attach_drone_damage_trail(d)
	if _crash_cam == null or not is_instance_valid(_crash_cam):
		_crash_cam = Camera3D.new()
		_crash_cam.name = "CrashOrbitCamera"
		_crash_cam.fov = 58.0
		_crash_cam.near = 0.08
		_crash_cam.far = 3200.0
		_crash_cam.cull_mask = 1
		add_child(_crash_cam)
	_crash_cam_target_pos = d.global_position
	var world := get_world_3d()
	var space := world.direct_space_state if world != null else null
	var chosen_pos := _crash_cam_target_pos + Vector3(2.6, 1.35, 2.2)
	var exclude: Array[RID] = [d.get_rid()]
	for i in range(6):
		var ang := TAU * float(i) / 6.0 + 0.45
		var cand := _crash_cam_target_pos + Vector3(cos(ang) * 2.8, 1.35, sin(ang) * 2.8)
		cand.y = maxf(cand.y, _find_ground_y(cand.x, cand.z) + 0.55)
		if space == null:
			chosen_pos = cand
			_crash_cam_orbit = ang
			break
		var q := PhysicsRayQueryParameters3D.create(_crash_cam_target_pos + Vector3.UP * 0.25, cand)
		q.collision_mask = 1
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			chosen_pos = cand
			_crash_cam_orbit = ang
			break
		if i == 0:
			var hp: Vector3 = hit.get("position", cand)
			var dir := (cand - _crash_cam_target_pos).normalized()
			chosen_pos = hp - dir * 0.35
			_crash_cam_orbit = ang
	_crash_cam.global_position = chosen_pos
	_crash_cam.look_at(_crash_cam_target_pos + Vector3.UP * 0.15, Vector3.UP)
	_crash_cam.current = true
	camera = _crash_cam
	_crash_cam_active = true


func _update_crash_camera(delta: float) -> void:
	if not _crash_cam_active or _crash_cam == null or not is_instance_valid(_crash_cam):
		return
	var d := get_node_or_null("Drone") as Drone
	if d != null and is_instance_valid(d):
		_crash_cam_target_pos = _crash_cam_target_pos.lerp(d.global_position, clampf(delta * 8.0, 0.0, 1.0))
	_crash_cam_orbit += delta * 0.38
	var desired := _crash_cam_target_pos + Vector3(cos(_crash_cam_orbit) * 2.85, 1.35, sin(_crash_cam_orbit) * 2.85)
	desired.y = maxf(desired.y, _find_ground_y(desired.x, desired.z) + 0.55)
	var world := get_world_3d()
	if world != null and world.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(_crash_cam_target_pos + Vector3.UP * 0.25, desired)
		q.collision_mask = 1
		if d != null and is_instance_valid(d):
			q.exclude = [d.get_rid()]
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", desired)
			desired = hp - (desired - _crash_cam_target_pos).normalized() * 0.35
			desired.y = maxf(desired.y, _find_ground_y(desired.x, desired.z) + 0.45)
	_crash_cam.global_position = _crash_cam.global_position.lerp(desired, clampf(delta * 5.0, 0.0, 1.0))
	_crash_cam.look_at(_crash_cam_target_pos + Vector3.UP * 0.15, Vector3.UP)


func _deactivate_crash_camera() -> void:
	_crash_cam_active = false
	if _crash_smoke_trail != null and is_instance_valid(_crash_smoke_trail):
		DestructionFxScript.detach_and_fade_trail(_crash_smoke_trail, self)
	_crash_smoke_trail = null
	var d := get_node_or_null("Drone") as Drone
	var fpv := d.get_node_or_null("FPVCamera") as Camera3D if d != null and is_instance_valid(d) else null
	if fpv != null and is_instance_valid(fpv):
		fpv.current = true
		camera = fpv
	_refresh_model_visibility()


func _on_drone_crashed(reason: String) -> void:
	if is_operator_launch_active() or is_catapult_launch_active():
		return
	if _crash_handled_sortie:
		return
	var crash_node := get_node_or_null("Drone") as Drone
	if _payload_dropped and _payload_enabled \
			and crash_node != null and not crash_node.visible:
		return
	_crash_handled_sortie = true
	var msg := _txt("« АВАРІЯ! ЗНИЩЕНО: %s » [НАТИСНІТЬ R ДЛЯ ВІДНОВЛЕННЯ]",
			"« CRASH: %s » [PRESS R TO RESPAWN]") % reason
	match reason:
		"SHOT_DOWN":
			msg = _txt("« КРАШ: ДРОН ЗБИТО ВОГНЕМ » [АВТОРЕСПАВН...]",
					"« CRASH: DRONE SHOT DOWN » [AUTO-RESPAWN...]")
		"WATER_IMPACT":
			msg = _txt("« КРАШ: ПАДІННЯ У ВОДУ » [АВТОРЕСПАВН...]",
					"« CRASH: WATER IMPACT » [AUTO-RESPAWN...]")
		"BATTERY_EMPTY":
			msg = _txt("« КРАШ: РОЗРЯДЖЕНА БАТАРЕЯ » [АВТОРЕСПАВН...]",
					"« CRASH: BATTERY DEPLETED » [AUTO-RESPAWN...]")
		"HARD_IMPACT":
			msg = _txt("« КРАШ: СИЛЬНИЙ УДАР ОБ ПЕРЕШКОДУ » [АВТОРЕСПАВН...]",
					"« CRASH: HARD OBSTACLE IMPACT » [AUTO-RESPAWN...]")
		"INVERTED_ON_GROUND":
			msg = _txt("« КРАШ: ДРОН ПЕРЕВЕРНУТИЙ НА ЗЕМЛІ » [АВТОРЕСПАВН...]",
					"« CRASH: INVERTED ON GROUND » [AUTO-RESPAWN...]")
		"PROP_FAILURE":
			msg = _txt("« КРАШ: ВТРАТА ПРОПЕЛЕРІВ У ПОЛЬОТІ » [АВТОРЕСПАВН...]",
					"« CRASH: PROPELLER FAILURE » [AUTO-RESPAWN...]")
		_:
			msg = _txt("« КРАШ: %s » [АВТОРЕСПАВН...]",
					"« CRASH: %s » [AUTO-RESPAWN...]") % reason
	var crash_drone := get_node_or_null("Drone") as Node3D
	if crash_drone != null:
		CombatSfxScript.play_drone_impact(self, crash_drone.global_position, 0.0)
		_route_last_sfx_bus(&"Combat")
		CombatSfxScript.play_boom(self, crash_drone.global_position, -7.0)
		_route_last_sfx_bus(&"Combat")
	_activate_crash_camera(reason)
	var has_next := consume_sortie_airframe(reason)
	if not has_next:
		msg = _txt("« ОСТАННІЙ БОРТ ВТРАЧЕНО (0/%d) »", "« FINAL AIRFRAME LOST (0/%d) »") % _sortie_airframes_total
	elif not _mission_finished:
		if _airframes_limited():
			msg += " [%s %d/%d]" % [_txt("БОРТ", "CRAFT"), _sortie_airframes_left, _sortie_airframes_total]
		_schedule_auto_respawn(2.1, reason)
	_set_flash(msg)


func _on_training_auto_restart() -> void:
	if _mission_finished or Global.play_mode != Global.PlayMode.TRAINING:
		return
	var tree := get_tree()
	if tree == null or tree.paused or not is_inside_tree():
		return
	_respawn_and_rearm()


var _wind_field = WindFieldSystemScript.new()
var _current_wind_vector: Vector3 = Vector3.ZERO
var _mp_bridge: Node = null
var _ghost_racing: Node = null


func _setup_update3_systems() -> void:
	_mp_bridge = MultiplayerBridgeScript.attach_if_active(self)
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		if _ghost_racing == null or not is_instance_valid(_ghost_racing):
			_ghost_racing = GhostRacingManagerScript.new()
			_ghost_racing.name = "GhostRacingManager"
			add_child(_ghost_racing)
			_ghost_racing.call("setup", self, _get_current_map_id(), true)
			if int(_ghost_racing.call("get_active_ghost_count")) > 0:
				_ghost_racing.call("start_race")


func _update_wind_simulation(delta: float) -> void:
	var drone_body := _get_perf_drone()
	if drone_body == null:
		return
	if not bool(GameSettings.hud_config.get("wind_sim", true)):
		_wind_field.reset()
		if _current_wind_vector != Vector3.ZERO:
			_current_wind_vector = Vector3.ZERO
			drone_body.set_wind(Vector3.ZERO)
		return
	var diff_wind_scale: float = Global.get_difficulty_wind_scale() if Global.play_mode == Global.PlayMode.COMBAT else 1.0
	_current_wind_vector = _wind_field.sample_wind(
		drone_body.global_position, _ground_y, _weather,
		_get_current_map_id(), diff_wind_scale, delta
	)
	drone_body.set_wind(_current_wind_vector)


func _refresh_model_visibility() -> void:
	if _model_root == null or not is_instance_valid(_model_root):
		var d_ref := get_node_or_null("Drone")
		if d_ref != null:
			_model_root = d_ref.get_node_or_null("DroneModel") as Node3D
			_fpv_rig = _model_root
	if _model_root == null or not is_instance_valid(_model_root):
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	var fpv_cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	var third_person := (camera != null and camera.name != "FPVCamera") and not _bomb_cam_active
	if fpv_cam != null and fpv_cam.current and not _bomb_cam_active:
		third_person = false
	var show_wh := (not _has_mounted_weapon()) and _has_hanging_warhead()
	if _bomb_cam_active:
		# Downward belly bomb sight must never be blocked by the drone body or belly weapon barrels.
		_model_root.visible = false
		_apply_combat_fpv_camera(false, p)
		DronePropellerSystemScript.update_fpv_prop_blur(_model_root, [], false)
	elif not third_person:
		var props_on := GameSettings == null or GameSettings.is_fpv_props_visible()
		_model_root.visible = _rig_visible or props_on or _has_mounted_weapon()
		_apply_combat_fpv_camera(false, p)
		var cam_pos: Vector3 = fpv_cam.get_meta("base_pos", p.get("fpv_cam_pos", Vector3.ZERO)) \
				if fpv_cam != null else p.get("fpv_cam_pos", Vector3.ZERO)
		DroneCatalog.apply_ufds_fpv_visibility(_model_root, Global.drone_preset, cam_pos,
				false, _rig_visible and show_wh, _has_mounted_weapon())
		_apply_quad_ufds_weapon_framing(p, true)
		_update_fpv_prop_blur()
	else:
		_model_root.visible = true
		_apply_combat_fpv_camera(false, p)
		DroneCatalog.apply_ufds_fpv_visibility(_model_root, Global.drone_preset, Vector3.ZERO,
				true, _has_hanging_warhead(), _has_mounted_weapon())
		_apply_quad_ufds_weapon_framing(p, false)
		DronePropellerSystemScript.update_fpv_prop_blur(_model_root, [], false)
	# Legacy Drone1.tscn propellers outside DroneModel stay hidden so only DroneModel renders.
	var drone_node := get_node_or_null("Drone")
	if drone_node != null:
		for prop in drone_node.find_children("*", "Propeller", true, false):
			if prop.has_method("set_visibility"):
				prop.call("set_visibility", false)
			elif prop is VisualInstance3D:
				(prop as VisualInstance3D).visible = false


func _local_pos_in(node: Node3D, ancestor: Node3D) -> Vector3:
	if node == null or ancestor == null:
		return Vector3.ZERO
	var pos := Vector3.ZERO
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			pos = (cur as Node3D).transform * pos
		cur = cur.get_parent()
	return pos


func _apply_quad_ufds_weapon_framing(p: Dictionary, is_fpv: bool) -> void:
	if _model_root == null or not is_instance_valid(_model_root):
		return
	var weapon_vis := _model_root.get_node_or_null("MountedWeaponVisual") as Node3D
	if weapon_vis == null or not is_instance_valid(weapon_vis):
		return
	var weapon_id := ""
	if _weapon_controller != null and is_instance_valid(_weapon_controller) \
			and _weapon_controller.has_method("get_weapon_id"):
		weapon_id = str(_weapon_controller.call("get_weapon_id"))
	elif weapon_vis.has_meta("weapon_id"):
		weapon_id = str(weapon_vis.get_meta("weapon_id"))
	if weapon_id.is_empty() or weapon_id == "none":
		return
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	var cam_pos: Vector3 = p.get("fpv_cam_pos", Vector3.ZERO)
	if cam != null and cam.has_meta("base_pos"):
		cam_pos = cam.get_meta("base_pos") as Vector3
	var cam_pitch: float = GameSettings.get_camera_tilt(Global.drone_preset) if GameSettings != null \
			else float(p.get("fpv_cam_pitch", 16.0))
	var combat_aim := Global != null and Global.play_mode == Global.PlayMode.COMBAT
	var use_fpv := is_fpv
	DroneCatalog.apply_fpv_weapon_framing(weapon_vis, _model_root, weapon_id,
			cam_pos, cam_pitch, use_fpv, combat_aim)
	if _weapon_controller != null and is_instance_valid(_weapon_controller) \
			and _weapon_controller.has_method("refresh_weapon_rest_transform"):
		_weapon_controller.call("refresh_weapon_rest_transform")


func _update_fpv_prop_blur() -> void:
	if _model_root == null or not is_instance_valid(_model_root):
		return
	var is_fpv := (camera == null or camera.name == "FPVCamera") and not _bomb_cam_active
	if not is_fpv:
		DronePropellerSystemScript.update_fpv_prop_blur(_model_root, [], false)
		return
	var d := _get_perf_drone()
	var rpms: Array = []
	if d != null:
		var raw_rpms = d.get("_rpms")
		if raw_rpms is Array:
			rpms = raw_rpms
	DronePropellerSystemScript.update_fpv_prop_blur(_model_root, rpms, true)


## Для 3" cinewhoop лишаємо в FPV тільки передні дути/мотори/гвинти.
func _uman_hide_chassis() -> void:
	var root := _model_root
	if root == null or not is_instance_valid(root):
		return
	var keep_nodes: Array[Node] = []
	for p in get_tree().get_nodes_in_group("drone_prop_pivot"):
		if p is Node3D and root.is_ancestor_of(p):
			var nm := String(p.name)
			if nm.contains("FL") or nm.contains("FR"):
				keep_nodes.append(p)
	for mi in _uman_all_meshes(root):
		var keep := false
		var mn := String(mi.name).to_lower()
		if mn.contains("_duct"):
			keep = true
		for kp in keep_nodes:
			if kp.is_ancestor_of(mi):
				keep = true
				break
		if not keep:
			mi.visible = false


func _uman_all_meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_uman_all_meshes(c))
	return out


## The mobile HUD is customized and persisted by the player. Loading a level
## must not silently overwrite those preferences. Keep legacy non-mobile defaults.
func _apply_flight_hud_defaults() -> void:
	if _is_mobile_runtime():
		return
	GameSettings.hud_config["crosshair"] = true
	GameSettings.hud_config["status"] = false
	GameSettings.hud_config["speed"] = false
	GameSettings.hud_config["altitude"] = false
	GameSettings.hud_config["heading"] = false
	GameSettings.hud_config["sticks"] = true
	GameSettings.hud_config["osd"] = true


func _is_mobile_runtime() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")


func _configure_fixed_wing_fpv(node: Node) -> void:
	if node == null:
		return
	var hide_props := bool(DroneCatalog.preset(Global.drone_preset).get("fpv_hide_props", false))
	var hide_warhead := _has_mounted_weapon() or not _has_hanging_warhead()
	if node is MeshInstance3D:
		if node.name == "VolumetricMuzzleFlash":
			return
		var fmi := node as MeshInstance3D
		if fmi.get_meta("workshop_replaced_hidden", false) or fmi.get_meta("workshop_led_disabled", false):
			fmi.visible = false
			return
		if _is_mounted_weapon_node(node):
			(node as MeshInstance3D).visible = true
			return
		var mesh_name := String(node.name).to_lower()
		var camera_part := mesh_name.contains("camera") or mesh_name.contains("cam") \
				or mesh_name.contains("gimbal") or mesh_name.contains("lens") \
				or mesh_name.contains("hood") or mesh_name.contains("thermal") \
				or mesh_name.contains("irst")
		var warhead_part := _is_warhead_mesh_name(mesh_name)
		var prop_part := hide_props and (mesh_name.contains("propeller") \
				or mesh_name.contains("prop_") or mesh_name.contains("propblurdisk"))
		(node as MeshInstance3D).visible = not camera_part and not prop_part \
				and not (hide_warhead and (warhead_part \
				or (_fpv_payload != null and _is_under(node, _fpv_payload))))
	elif node is Node3D and (node.name == "propeller_rear" \
			or node.is_in_group("drone_prop_pivot")):
		(node as Node3D).visible = not hide_props
	for child in node.get_children():
		_configure_fixed_wing_fpv(child)


func _is_under(node: Node, ancestor: Node) -> bool:
	var cur := node
	while cur != null:
		if cur == ancestor:
			return true
		cur = cur.get_parent()
	return false


## Lift the FPV camera above the combat airframe so the warhead/nose stays in
## the lower part of the frame instead of blocking the crosshair.
func _apply_combat_fpv_camera(on: bool, p: Dictionary) -> void:
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam == null:
		return
	if not cam.has_meta("base_pos"):
		cam.set_meta("base_pos", cam.position)
	if not cam.has_meta("base_rot"):
		cam.set_meta("base_rot", cam.rotation_degrees)
	var base: Vector3 = cam.get_meta("base_pos")
	var base_rot: Vector3 = cam.get_meta("base_rot")
	if on:
		if bool(p.get("heavy_bomber", false)):
			# Baba Yaga's rack/battery filled half of the FPV frame.  Only the
			# external mines are drawn now (see _configure_model_for_camera),
			# and the lens sits behind them with a shallow down-angle so they
			# read at the lower edge without blocking the target.
			cam.position = base + Vector3(0.0, 0.10, 1.35)
			if _has_mounted_weapon():
				cam.position += Vector3(0.0, 0.0, 0.08)
			if not bool(cam.get_meta("bomb_view_active", false)):
				cam.set_meta("desired_local_pos", cam.position)
			cam.rotation_degrees = Vector3(base_rot.x - 10.0, base_rot.y, base_rot.z)
			return
		var model_size := maxf(float(p.get("model_size", 0.38)), 0.2)
		var k := clampf(model_size / 0.38, 0.55, 1.6)
		cam.position = base + Vector3(0.0, 0.075 * k, 0.025 * k)
		if _has_mounted_weapon():
			cam.position += Vector3(0.0, 0.014, 0.04) * k
		if not bool(cam.get_meta("bomb_view_active", false)):
			cam.set_meta("desired_local_pos", cam.position)
		cam.rotation_degrees = base_rot
	else:
		cam.position = base
		if not bool(cam.get_meta("bomb_view_active", false)):
			cam.set_meta("desired_local_pos", cam.position)
		cam.rotation_degrees = base_rot


func _station_demo() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	d.freeze = true
	# Dynamic perspective framing the locomotive, platform canopy, station terminal, and rails
	d.global_position = Vector3(18.0, _ground_y + 4.5, -238.0)
	d.look_at(Vector3(-12.0, _ground_y + 2.2, -225.0), Vector3.UP)
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null:
		cam.fov = 82.0


func _setup_hydro_ram_test() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var station := get_node_or_null("HydroelectricPowerStation_Dnipro") as Node3D
	var target_pt := Vector3(380.0, _ground_y + 1.0, -50.0)
	if station != null:
		target_pt = station.to_global(Vector3(0.0, 2.0, -28.0))
	var approach_dir := (target_pt - Vector3(230.0, _ground_y, 40.0)).normalized()
	d.global_position = target_pt - approach_dir * 18.0
	d.look_at(target_pt, Vector3.UP)
	d.linear_velocity = approach_dir * 38.0



## Collects the horizontal positions of every instanced tree so the combat
## spawn can avoid landing inside a copse.
func _tree_positions_snapshot() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _map_root == null:
		return out
	for node in _map_root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var n := String(mmi.name).to_lower()
		if not (n.contains("leaves") or n.contains("trunks") or n.contains("canop")):
			continue
		for i in range(mmi.multimesh.instance_count):
			var origin := mmi.multimesh.get_instance_transform(i).origin
			out.append(Vector2(origin.x, origin.z))
	return out


## Picks the best point inside a spiral around `origin`, preferring a full
## `clearance` from every tree; falls back to the most open candidate.
func _find_clear_spawn(origin: Vector2, trees: PackedVector2Array,
		clearance: float) -> Vector2:
	var best := origin
	var best_d2 := -1.0
	var clear_d2 := clearance * clearance
	for ring in range(0, 5):
		var dist := 0.0 if ring == 0 else float(ring) * 7.0
		var steps := 1 if ring == 0 else 14
		for s in range(steps):
			var ang := TAU * float(s) / float(steps)
			var p := origin + Vector2(cos(ang), sin(ang)) * dist
			if absf(p.x) > 455.0 or absf(p.y) > 455.0:
				continue
			var min_d2 := 1.0e20
			for t in trees:
				min_d2 = minf(min_d2, p.distance_squared_to(t))
			if min_d2 > best_d2:
				best_d2 = min_d2
				best = p
			if min_d2 >= clear_d2:
				return p
	return best
