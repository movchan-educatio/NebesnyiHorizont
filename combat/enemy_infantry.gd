## Enemy rifleman: a Blender-authored soldier who spots the armed drone,
## shoulders his rifle and fires small-arms bursts.  He is a bonus threat like
## the AA nest, not one of the ten TGT objectives, and can be destroyed by
## bombs, explosions or a kamikaze hit.
class_name EnemyRifleman
extends StaticBody3D

const CharacterClearanceScript := preload("res://scripts/util/character_clearance.gd")

signal destroyed(points: int)

const RIFLEMAN_SCENE = preload("res://Assets/combat/rifleman.glb")
const INFANTRY_IMPOSTOR_ATLAS := "res://Assets/combat/soldier_impostor_atlas.png"
## The authored, articulated rifleman. This one has separate leg/arm meshes and
## a sane 1.9 m skeleton, unlike the HECU rip whose bind matrices are scaled x100
## and collapse inside Godot.
const SOLDIER_MODEL := "res://Assets/combat/rifleman.glb"
const MOBILE_TARGET_SCALE := 1.20
const GLOBAL_INFANTRY_SCALE := 1.80
const LOD_NEAR_IN := 105.0
const LOD_NEAR_OUT := 135.0
const LOD_MAX_VISIBLE := 650.0
const PELLETS := 7
const TracerScript = preload("res://combat/tracer.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const HitFxScript = preload("res://combat/hit_fx.gd")
const DestructionFxScript = preload("res://combat/destruction_fx.gd")
const Fragments = preload("res://combat/infantry_fragments.gd")
const TerrainQueryScript = preload("res://scripts/util/terrain_height_query.gd")
const BattlefieldDirectorScript = preload("res://combat/battlefield_director.gd")

@export var max_health := 55.0
@export var points := 150
@export var detect_range := 142.0
@export var tracer_damage := 24.0
@export var tracer_speed := 102.0
@export var burst_shots := 4
@export var shot_interval := 0.13
@export var burst_pause_min := 0.85
@export var burst_pause_max := 1.45
## A drone this close triggers squad reactions: ~55% scatter/seek cover,
## while the remaining ~45% track and actively engage with small-arms fire.
@export var panic_range := 88.0
@export var panic_chance := 0.55
@export var scatter_speed := 7.2
@export var variant: String = ""

var health := 0.0
var is_destroyed := false

var _drone: Drone = null
var _combat: Node = null
var _model: Node3D = null
const FieldVisuals := preload("res://combat/field_visuals.gd")
const FieldEffect := preload("res://combat/field_effect.gd")
var _visuals: FieldVisuals
var _shadow: MeshInstance3D
var _step_origin := Vector3.ZERO
var _breath := 0.0
var _flinch := 0.0
var _pitch: Node3D = null
var _muzzle: Node3D = null
var _label: Label3D = null
var _disabled := false
var _los_clear := false
var _distance := 999.0
## Low-end presets tick distant AI at 1/3 rate.
var _ai_low := false
var _ai_tick := 0
var _ai_accum := 0.0
var _los_timer := 0.0
## Distance-aware LOS update cadence + cached group scans.
var _player_dist := 1e9
var _group_cache: Dictionary = {}
var _group_cache_timer := 0.0
var _burst_left := 0
var _shot_cd := 0.0
var _recover := 1.2
var _recoil := 0.0
var _demo_miss := false
var _demo_visual := false
var _meshes: Array[MeshInstance3D] = []
var _detailed_rig: DetailedSoldierRig = null
var _flash_material: StandardMaterial3D = null
var _flash_token := 0
var _last_hit_fx_ms := 0
var _lod_proxy: Node3D = null
var _lod_impostor: Sprite3D = null
var _using_proxy := false
var _lod_tick := 0.0
var _lod_last_cam_id := 0
var _lod_last_fov := -1.0
var _lod_last_cam_pos := Vector3(1e9, 1e9, 1e9)

## Physics queries are reused between ticks: only from/to/exclude are rewritten.
var _ground_query: PhysicsRayQueryParameters3D = null
var _step_query: PhysicsRayQueryParameters3D = null
var _step_side_query: PhysicsRayQueryParameters3D = null
var _roof_query: PhysicsRayQueryParameters3D = null
var _body_overlap_query := PhysicsShapeQueryParameters3D.new()
static var _nav_clearance_shape: CylinderShape3D = null
var _los_query: PhysicsRayQueryParameters3D = null
var _ray_exclude: Array[RID] = []
## Distant (>120 m) LOS results are held for ~1/6 s instead of raycasting at 60 Hz.
var _far_los_at_ms := -1000
var _far_los_clear := false
var _far_los_target: Object = null

## Muzzle-flash geometry and materials are shared class-wide; only the fading
## outer material is cloned per shot so overlapping flashes do not fight over it.
static var _muzzle_outer_mesh: SphereMesh = null
static var _muzzle_core_mesh: SphereMesh = null
static var _muzzle_outer_mesh_demo: SphereMesh = null
static var _muzzle_core_mesh_demo: SphereMesh = null
static var _muzzle_outer_mat: StandardMaterial3D = null
static var _muzzle_core_mat: StandardMaterial3D = null

# Simple procedural locomotion, driven by the Blender hip/knee pivots.
var _hip_l: Node3D = null
var _knee_l: Node3D = null
var _hip_r: Node3D = null
var _knee_r: Node3D = null
var _anim: AnimationPlayer = null
var _walk_phase := 0.0
var _step_timer := 0.0
## Per-unit and squad-wide cooldowns keep radio barks from stacking into noise.
var _callout_cd := 0.0
static var _last_callout_ms := 0
var _stride := 0.0
var _patrol_active := false
var _patrol_origin := Vector3.ZERO
var _patrol_axis := Vector3.FORWARD
var _patrol_range := 0.0
var _patrol_speed := 0.0
var _patrol_dir := 1.0
var _patrol_flip_cd := 0.0
var _patrol_pause_timer := 0.0
var _patrol_avoid_side := 1.0
var _patrol_avoid_timer := 0.0
var _patrol_avoid_dir := Vector3.ZERO
var _patrol_stuck_anchor := Vector3.ZERO
var _patrol_stuck_timer := 0.0
var _patrol_reanchor_strikes := 0
var _patrol_recent_flips := 0
var _patrol_flip_window := 0.0
var _advance_block_cd := 0.0
var _panic_state := 0          # 0 calm, 1 scattering/seeking cover, 2 in cover
var _panic_timer := 0.0
var _panic_dir := Vector3.ZERO
var _panic_steer_lock := 0.0
var _panic_blocked_timer := 0.0
var _panic_steer_count := 0
var _panic_moved_dist := 0.0
var _panic_checked := false
var _threat_eval_timer := 0.0
var _cover_target := Vector3.ZERO
var _has_cover_target := false
var _role_evader := false
var _tactic_role := 0            # 0 flanker, 1 cover seeker, 2 dive-prone survivor, 3 AA hunter
var _flank_angle := 0.55
var _dive_prone_timer := 0.0
var _dive_blend := 0.0
var _dive_cooldown := 0.0
var _prone_pose := 0.0
var _mag_capacity := 15
var _mag_rounds := 15
var _reload_timer := 0.0
var _suppress_timer := 0.0
var _crouching := false
var _scan_phase := 0.0
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _tactical_knee := false
var _flank_timer := 0.0
var _flank_dir := 1.0
var _alert_forwarded := false
var _collision_node: CollisionShape3D = null
var _collision_box: BoxShape3D = null
var _convoy_target: Node3D = null
var _run_lean_x := 0.0
var _run_bank_z := 0.0
var _prev_inf_yaw := 0.0
var _sprint_bob_y := 0.0
const CaptureNet := preload("res://combat/capture_net.gd")
var _net_cooldown := 0.0
var _ew_gun_jammer_id := ""
var _ew_gun_active := false
var _radar_cued := false
var _eff_detect_range := 142.0


func _exit_tree() -> void:
	_clear_ew_rifle_beam()


func _resolve_infantry_class() -> void:
	if variant.is_empty():
		var cls_roll := absi(get_instance_id()) % 20
		if cls_roll < 9:
			variant = "assault"
		elif cls_roll < 13:
			variant = "heavy"
		elif cls_roll < 16:
			variant = "sniper"
		elif cls_roll < 18:
			variant = "shotgun"
		else:
			variant = "ew_rifle"
	else:
		variant = DetailedSoldierRig.normalize_variant_id(variant)
	match variant:
		"heavy":
			max_health = maxf(max_health, 76.0)
			tracer_speed = 170.0
			shot_interval = minf(shot_interval, 0.11)
			points = maxi(points, 190)
		"sniper":
			max_health = maxf(max_health, 62.0)
			tracer_speed = 255.0
			shot_interval = 1.35
			burst_pause_min = 1.6
			burst_pause_max = 2.4
			points = maxi(points, 220)
		"shotgun":
			# Anti-drone C-UAS shotgunner: deadly close-range buckshot spread
			max_health = maxf(max_health, 65.0)
			tracer_speed = 100.0
			shot_interval = 0.52
			burst_pause_min = 1.15
			burst_pause_max = 1.75
			points = maxi(points, 240)
			add_to_group("cuas_shotgun")
		"ew_rifle":
			# Anti-drone directional RF gun operator: projects live directional EW beam
			max_health = maxf(max_health, 60.0)
			detect_range = maxf(detect_range, 108.0)
			tracer_damage = 0.0
			burst_shots = 1
			shot_interval = 0.45
			burst_pause_min = 0.6
			burst_pause_max = 0.9
			points = maxi(points, 280)
			add_to_group("cuas_ew_rifle")
	health = max_health


func _ready() -> void:
	health = max_health
	add_to_group("combat_target")
	add_to_group("enemy_infantry")
	collision_layer = 1
	collision_mask = 1
	_disabled = _qa_disabled()
	_ai_low = QualityManager.get_active_level() == QualityManager.Level.LOW
	var id_hash := absi(get_instance_id())
	_strafe_dir = -1.0 if (id_hash % 2 == 0) else 1.0
	_tactic_role = id_hash % 4
	_flank_angle = (0.48 + 0.08 * float(id_hash % 4)) * _strafe_dir
	_role_evader = (_tactic_role == 1 or _tactic_role == 2)
	if _tactic_role == 3:
		detect_range = maxf(detect_range, 152.0)
		burst_shots = maxi(burst_shots, 5)
		burst_pause_min = minf(burst_pause_min, 0.72)
		burst_pause_max = minf(burst_pause_max, 1.25)
	# Deterministic per-soldier gait offset so squads never march in lockstep.
	_walk_phase = fmod(float(abs(get_instance_id())) * 0.6180339, TAU)
	_resolve_infantry_class()
	# Specialists hold their post instead of repeatedly diving when the drone approaches.
	if variant in ["shotgun", "ew_rifle"]:
		_role_evader = false
		panic_range = 0.0
		_recover = 0.45
	_build()
	var field := FieldVisuals.level_for(self)
	if field and _model:
		_visuals = FieldVisuals.new()
		_visuals.attach(self, 2.4)
		FieldVisuals.finish_model(field, _model, Color.WHITE, 0.0, true)
		_shadow = FieldVisuals.shadow(self)
	_build_lod_proxy()
	# Uniform +50% scale boost over baseline (1.80x) across all platforms (and mobile visual scale on top),
	# scaling visuals, LOD proxy, and CollisionShape3D together cleanly.
	scale *= Vector3.ONE * GLOBAL_INFANTRY_SCALE
	if _mobile_visual_lod_enabled():
		scale *= Vector3.ONE * MOBILE_TARGET_SCALE
	var scene := _find_level_scene()
	_drone = scene.get_node_or_null("Drone") as Drone if scene != null else null
	_combat = scene.get_node_or_null("CombatSystem") if scene != null else null
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			tracer_damage = 18.0
			detect_range = 95.0
			burst_shots = 3
		Global.Difficulty.ACE:
			tracer_damage = 30.0
			detect_range = 148.0
			burst_shots = 5
		_:
			tracer_damage = 24.0
			detect_range = 120.0
			burst_shots = 4
	if variant == "heavy":
		burst_shots += 2
	elif variant == "sniper":
		detect_range *= 1.25
		tracer_damage *= 1.8
		burst_shots = 1
	elif variant == "shotgun":
		detect_range = minf(detect_range, 62.0)
		# Seven pellets retain the old five-pellet maximum damage per shell.
		tracer_damage = 57.5 / PELLETS
		burst_shots = 2
	elif variant == "ew_rifle":
		detect_range = maxf(detect_range, 108.0)
		tracer_damage = 0.0
	# Mission 1 (TAC-01) slightly eases fire cadence for introductory sorties
	# while keeping rifle hits genuinely dangerous (4-6 hits drops a drone).
	if Global.play_mode == Global.PlayMode.COMBAT and Global.special_mission == 0 \
			and Global.combat_mission == 1:
		max_health = 38.0
		health = max_health
		if variant != "shotgun":
			tracer_damage = maxf(tracer_damage * 0.85, 16.0)
		detect_range *= 0.82
		if variant not in ["sniper", "shotgun"]:
			burst_shots = maxi(3, burst_shots - 1)
			shot_interval = 0.16
		burst_pause_min = 1.6
		burst_pause_max = 2.4


func _ensure_ray_queries() -> void:
	if _ground_query != null:
		return
	_ground_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN)
	_ground_query.collision_mask = 1
	_step_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.FORWARD)
	_step_query.collision_mask = 1
	_step_side_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.FORWARD)
	_step_side_query.collision_mask = 1
	_roof_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN)
	_roof_query.collision_mask = 1
	_roof_query.collide_with_areas = false
	_los_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.FORWARD)
	_los_query.collision_mask = 1
	_los_query.collide_with_areas = false
	if _nav_clearance_shape == null:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.56
		cyl.height = 2.30
		_nav_clearance_shape = cyl


static func _ensure_muzzle_resources() -> void:
	if _muzzle_outer_mat != null:
		return
	_muzzle_outer_mesh = SphereMesh.new()
	_muzzle_outer_mesh.radius = 0.13 * 1.15
	_muzzle_outer_mesh.height = 0.26 * 1.15
	_muzzle_outer_mesh.radial_segments = 8
	_muzzle_outer_mesh.rings = 4
	_muzzle_outer_mesh_demo = SphereMesh.new()
	_muzzle_outer_mesh_demo.radius = 0.13 * 1.35
	_muzzle_outer_mesh_demo.height = 0.26 * 1.35
	_muzzle_outer_mesh_demo.radial_segments = 8
	_muzzle_outer_mesh_demo.rings = 4
	_muzzle_core_mesh = SphereMesh.new()
	_muzzle_core_mesh.radius = 0.06 * 1.15
	_muzzle_core_mesh.height = 0.12 * 1.15
	_muzzle_core_mesh.radial_segments = 6
	_muzzle_core_mesh.rings = 3
	_muzzle_core_mesh_demo = SphereMesh.new()
	_muzzle_core_mesh_demo.radius = 0.06 * 1.35
	_muzzle_core_mesh_demo.height = 0.12 * 1.35
	_muzzle_core_mesh_demo.radial_segments = 6
	_muzzle_core_mesh_demo.rings = 3
	_muzzle_outer_mat = StandardMaterial3D.new()
	_muzzle_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_muzzle_outer_mat.albedo_color = Color(1.0, 0.78, 0.26, 0.96)
	_muzzle_outer_mat.emission_enabled = true
	_muzzle_outer_mat.emission = Color(1.0, 0.55, 0.10)
	_muzzle_outer_mat.emission_energy_multiplier = 7.5
	_muzzle_core_mat = StandardMaterial3D.new()
	_muzzle_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_core_mat.albedo_color = Color(1.0, 0.96, 0.75)


func _build() -> void:
	# Prefer the detailed skinned soldier.  The old 58-box rifleman remains as
	# a fallback if the imported GLB is unavailable.
	var rig := DetailedSoldierRig.new()
	rig.name = "Model"
	add_child(rig)
	var team_id := 99
	if get("team") != null:
		team_id = int(get("team"))
	if rig.setup_rig(team_id, variant):
		_model = rig
		_detailed_rig = rig
		Fragments.prepare(rig)
		_muzzle = rig.muzzle
		if _muzzle == null:
			var marker := Marker3D.new()
			marker.name = "MuzzleFallback"
			marker.position = Vector3(0.0, 1.25, -0.85)
			rig.add_child(marker)
			_muzzle = marker
		_pitch = null
		_collect_meshes(_model)
	else:
		rig.queue_free()
		_model = _create_model()
		if _model == null:
			_build_fallback()
		else:
			_model.name = "Model"
			add_child(_model)
			_pitch = _model.find_child("PitchPivot", true, false) as Node3D
			_muzzle = _model.find_child("Muzzle", true, false) as Node3D
			_hip_l = _model.find_child("HipJoint_L", true, false) as Node3D
			_knee_l = _model.find_child("KneeJoint_L", true, false) as Node3D
			_hip_r = _model.find_child("HipJoint_R", true, false) as Node3D
			_knee_r = _model.find_child("KneeJoint_R", true, false) as Node3D
			if _pitch == null:
				# Authored rifleman: scale to human height, keep facing -Z (its rifle
				# already points that way) and build hip/knee pivots so the legs
				# actually walk instead of the soldier sliding around.
				_model.rotation.y = 0.0
				_setup_rifleman_rig(_model)
				_anim = _find_anim(_model)
			if _muzzle == null:
				var marker := Marker3D.new()
				marker.name = "MuzzleFallback"
				marker.position = Vector3(0.10, 1.39, -1.25)
				_model.add_child(marker)
				_muzzle = marker
			_collect_meshes(_model)

	_label = Label3D.new()
	_label.text = "INF"
	_label.font_size = 56
	_label.pixel_size = 0.0085
	_label.modulate = Color(1.0, 0.48, 0.20)
	_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	_label.outline_size = 12
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.position = Vector3(0, 3.9, 0)
	# No floating "INF" tag over each soldier; the player identifies infantry
	# visually.  The label is kept hidden for compatibility.
	_label.visible = false
	add_child(_label)

	var shape := BoxShape3D.new()
	shape.size = Vector3(1.10, 3.30, 1.10)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 1.98, 0)
	add_child(collision)
	_collision_box = shape
	_collision_node = collision


func _create_model() -> Node3D:
	if ResourceLoader.exists(SOLDIER_MODEL):
		var packed := load(SOLDIER_MODEL) as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				return model
	return RIFLEMAN_SCENE.instantiate() as Node3D


func _normalise_soldier(model: Node3D, height: float) -> void:
	var box := DroneCatalog.model_bounds(model)
	if box.size.y <= 0.0001:
		return
	model.scale = Vector3.ONE * (height / box.size.y)
	var after := DroneCatalog.model_bounds(model)
	var centre := after.get_center()
	model.global_position += Vector3(global_position.x - centre.x, 0.0,
			global_position.z - centre.z)
	model.global_position.y += global_position.y - after.position.y


## The rifleman ships as 58 separate rigid parts with the leg meshes split at
## the knee. Hang each leg on a hip pivot and a knee pivot so the generic
## locomotion code can swing them; the rifle stays in the hands.
func _setup_rifleman_rig(model: Node3D) -> void:
	_normalise_soldier(model, 3.30)
	if model.find_child("Thigh_L", true, false) == null:
		return
	var left := _make_leg_rig(model, -1.0, "L")
	_hip_l = left[0]
	_knee_l = left[1]
	var right := _make_leg_rig(model, 1.0, "R")
	_hip_r = right[0]
	_knee_r = right[1]


func _make_leg_rig(model: Node3D, side: float, suffix: String) -> Array:
	var upper := ["Thigh_" + suffix, "Thigh_pocket_" + suffix]
	var lower := ["Knee_" + suffix, "Shin_" + suffix, "Boot_" + suffix,
			"Boot_toe_" + suffix]
	var hip := Node3D.new()
	hip.name = "HipJoint_" + suffix
	model.add_child(hip)
	hip.position = Vector3(side * 0.145, 0.95, 0.0)
	var knee := Node3D.new()
	knee.name = "KneeJoint_" + suffix
	hip.add_child(knee)
	knee.position = Vector3(0.0, -0.43, -0.02)
	for part_name in upper:
		_reparent_part(model, hip, part_name)
	for part_name in lower:
		_reparent_part(model, knee, part_name)
	return [hip, knee]


func _reparent_part(model: Node3D, pivot: Node3D, part_name: String) -> void:
	var part := model.find_child(part_name, true, false) as Node3D
	if part != null:
		part.reparent(pivot, true)


func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null


func _build_fallback() -> void:
	# Keeps the threat visible if the GLB has not been imported yet.
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.43
	capsule.height = 3.72
	var body := MeshInstance3D.new()
	body.mesh = capsule
	body.position = Vector3(0, 1.54, 0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.22, 0.27, 0.14)
	body.material_override = material
	if FieldVisuals.level_for(self):
		_model = Node3D.new()
		_model.name = "FallbackModel"
		add_child(_model)
		_model.add_child(body)
	else:
		add_child(body)
	_meshes.append(body)
	var marker := Marker3D.new()
	marker.name = "MuzzleFallback"
	marker.position = Vector3(0.17, 2.42, -1.98)
	add_child(marker)
	_muzzle = marker


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if QualityManager.get_active_level() != QualityManager.Level.LOW:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 0.0
		_meshes.append(mi)
	for child in node.get_children():
		_collect_meshes(child)


func _build_lod_proxy() -> void:
	# Keep the desktop presentation unchanged; the simplified proxy is mobile-only.
	if not _mobile_visual_lod_enabled() or _model == null:
		return
	_lod_proxy = Node3D.new()
	_lod_proxy.name = "LodProxy"
	_lod_proxy.visible = false
	add_child(_lod_proxy)
	_lod_proxy.scale = Vector3.ONE * 2.16
	var atlas := load(INFANTRY_IMPOSTOR_ATLAS) as Texture2D \
			if ResourceLoader.exists(INFANTRY_IMPOSTOR_ATLAS) else null
	if atlas != null:
		_lod_impostor = Sprite3D.new()
		_lod_impostor.name = "FourViewInfantryImpostor"
		_lod_impostor.texture = atlas
		_lod_impostor.hframes = 2
		_lod_impostor.vframes = 2
		_lod_impostor.pixel_size = 1.88 / 512.0
		_lod_impostor.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_lod_impostor.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		_lod_impostor.position = Vector3(0.0, 0.94, 0.0)
		_lod_impostor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lod_proxy.add_child(_lod_impostor)
	else:
		# Safe fallback until the baked atlas has been imported by Godot.
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.21, 0.15)
		mat.roughness = 0.92
		mat.metallic = 0.04
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.25
		capsule.height = 1.18
		var sphere := SphereMesh.new()
		sphere.radius = 0.14
		sphere.height = 0.28
		var box := BoxMesh.new()
		box.size = Vector3(0.055, 0.055, 0.62)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(capsule, 0, Transform3D(Basis(), Vector3(0.0, 0.92, 0.0)))
		st.append_from(sphere, 0, Transform3D(Basis(), Vector3(0.0, 1.62, 0.0)))
		st.append_from(box, 0, Transform3D(Basis(), Vector3(0.18, 1.28, -0.22)))
		var proxy := MeshInstance3D.new()
		proxy.mesh = st.commit()
		proxy.material_override = mat
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lod_proxy.add_child(proxy)
		_meshes.append(proxy)


func _update_lod(delta: float) -> void:
	if _lod_proxy == null or _model == null:
		return
	if is_destroyed:
		_using_proxy = false
		_lod_proxy.visible = false
		_model.visible = true
		if _shadow != null and is_instance_valid(_shadow):
			_shadow.visible = true
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_id := cam.get_instance_id()
	var cam_fov := cam.fov
	var immediate := (cam_id != _lod_last_cam_id) or absf(cam_fov - _lod_last_fov) > 0.5 \
			or cam.global_position.distance_squared_to(_lod_last_cam_pos) > 16.0 or _using_proxy
	_lod_tick -= delta
	if _lod_tick > 0.0 and not immediate:
		return
	_lod_tick = 0.20
	_lod_last_cam_id = cam_id
	_lod_last_fov = cam_fov
	_lod_last_cam_pos = cam.global_position
	var dist := global_position.distance_to(cam.global_position)
	var zoom_mult := clampf(75.0 / maxf(cam_fov, 15.0), 1.0, 4.0)
	var eff_dist := dist / zoom_mult
	if _detailed_rig != null:
		_detailed_rig.set_mobile_animation_lod(eff_dist)
	if _lod_impostor != null:
		_update_impostor_frame(cam)
	_apply_animation_lod(eff_dist)
	if eff_dist > LOD_MAX_VISIBLE:
		# Beyond combat engagement visibility (650 m unzoomed): stop drawing rig/proxy.
		_using_proxy = true
		_model.visible = false
		_lod_proxy.visible = false
		if _shadow != null and is_instance_valid(_shadow):
			_shadow.visible = false
		_pause_lod_animation()
		return
	if _using_proxy:
		if eff_dist < LOD_NEAR_IN:
			_using_proxy = false
			_lod_proxy.visible = false
			_model.visible = true
			if _shadow != null and is_instance_valid(_shadow):
				_shadow.visible = true
			if _detailed_rig != null:
				_detailed_rig.set_process(true)
			_resume_lod_animation()
		else:
			_lod_proxy.visible = true
			_model.visible = false
			if _shadow != null and is_instance_valid(_shadow):
				_shadow.visible = false
	elif eff_dist > LOD_NEAR_OUT:
		_using_proxy = true
		_lod_proxy.visible = true
		_model.visible = false
		if _shadow != null and is_instance_valid(_shadow):
			_shadow.visible = false
		_pause_lod_animation()
	else:
		_model.visible = true
		_lod_proxy.visible = false
		if _shadow != null and is_instance_valid(_shadow):
			_shadow.visible = true
		_resume_lod_animation()


func _update_impostor_frame(cam: Camera3D) -> void:
	if _lod_impostor == null:
		return
	var to_camera := cam.global_position - global_position
	to_camera.y = 0.0
	if to_camera.length_squared() < 0.0001:
		return
	var local_dir := global_transform.basis.inverse() * to_camera.normalized()
	var angle := atan2(local_dir.x, -local_dir.z)
	if angle > PI * 0.75 or angle < -PI * 0.75:
		_lod_impostor.frame = 2 # back
	elif angle > PI * 0.25:
		_lod_impostor.frame = 1 # right
	elif angle < -PI * 0.25:
		_lod_impostor.frame = 3 # left
	else:
		_lod_impostor.frame = 0 # front


func _pause_lod_animation() -> void:
	if _anim == null or not _anim.is_playing():
		return
	if _mobile_visual_lod_enabled():
		_anim.pause()


func _resume_lod_animation() -> void:
	if not _mobile_visual_lod_enabled() or _anim == null \
			or _using_proxy or not _model.visible:
		return
	if _stride > 0.02 and _anim.get_animation_list().has("Walk") \
			and not _anim.is_playing():
		_anim.play("Walk")
		_anim.speed_scale = 1.0  # Near LOD: full speed (30 fps)


func _apply_animation_lod(dist: float) -> void:
	if not _mobile_visual_lod_enabled() or _anim == null or not _anim.is_playing():
		return
	# Near LOD (0–95 m): 30 fps
	# Mid LOD (95–260 m): 15 fps (playback speed 0.5)
	# Far LOD (>260 m): paused (speed 0.0)
	if dist < LOD_NEAR_IN:
		_anim.speed_scale = 1.0
	elif dist < 260.0:
		_anim.speed_scale = 0.5
	else:
		_anim.speed_scale = 0.0


func _mobile_visual_lod_enabled() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")


## Cached group snapshot.  Refreshing every frame was pure waste: soldier
## separation and ground exclusions only need a short stable snapshot.
func _cached_group(group_name: String) -> Array:
	var tree := get_tree()
	if tree == null:
		return []
	if _group_cache.is_empty() or (_group_cache_timer <= 0.0 and _player_dist <= 320.0):
		_group_cache_timer = 0.25 if _player_dist < 160.0 else 0.8
		_group_cache.clear()
		for g in ["enemy_infantry", "combat_target", "vehicle", "escort_convoy"]:
			_group_cache[g] = tree.get_nodes_in_group(g)
	var cached: Array = _group_cache.get(group_name, [])
	return cached


func _update_field_lod(delta: float) -> void:
	if _visuals:
		_step_origin = global_position
		_visuals.tick(delta)
		if _detailed_rig:
			_detailed_rig.set_process(_visuals._visible and not _using_proxy)
			if _lod_proxy == null:
				_detailed_rig.set_mobile_animation_lod(120.0 if _visuals._interval > 0.0 else 0.0)


func _physics_process(delta: float) -> void:
	_group_cache_timer = maxf(0.0, _group_cache_timer - delta)
	if is_destroyed or _disabled:
		return
	_update_field_lod(delta)
	if _detailed_rig != null:
		var has_tgt := (_drone != null and is_instance_valid(_drone)) \
				or (_convoy_target != null and is_instance_valid(_convoy_target))
		var engaging := _burst_left > 0 and _reload_timer <= 0.0 \
				and _los_clear and has_tgt
		_detailed_rig.set_firing(engaging)
	_clamp_to_map_bounds()
	# Visual LOD follows the camera independently of AI distance throttling or
	# the presence of a drone. Use every frame's delta for its 0.25 s timer.
	if _mobile_visual_lod_enabled():
		_update_lod(delta)
	if _drone == null or not is_instance_valid(_drone):
		var lvl := _find_level_scene()
		if lvl != null:
			_drone = lvl.get_node_or_null("Drone") as Drone
	if _drone == null:
		_burst_left = 0
		_tactical_knee = false
		_patrol_step(delta)
		return
	_player_dist = global_position.distance_to(_drone.global_position)
	var dist_sq := _player_dist * _player_dist
	if (_ai_low and dist_sq > 22500.0) or dist_sq > 28900.0:
		var step := 5 if dist_sq > 90000.0 else 3
		_ai_tick += 1
		if _ai_tick % step != 0:
			_ai_accum = minf(_ai_accum + delta, 0.25)
			return
	delta = minf(delta + _ai_accum, 0.25)
	_ai_accum = 0.0

	_net_cooldown = maxf(0.0, _net_cooldown - delta)
	_apply_recoil(delta)
	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)
	if _callout_cd > 0.0:
		_callout_cd = maxf(0.0, _callout_cd - delta)
	if _suppress_timer > 0.0:
		_suppress_timer = maxf(0.0, _suppress_timer - delta)
	else:
		_alert_forwarded = false
	_los_timer -= delta
	if _los_timer <= 0.0:
		if _player_dist <= 320.0:
			_los_timer = 0.25 if _player_dist < 160.0 else 0.8
			_update_target()
		else:
			# Far beyond any useful rifle range: skip the raycast entirely and
			# keep the unit passive until the player comes back.
			_los_timer = 0.8
			_los_clear = false
			_convoy_target = null
			_distance = _player_dist

	if _dive_cooldown > 0.0:
		_dive_cooldown = maxf(0.0, _dive_cooldown - delta)
	if _dive_prone_timer > 0.0:
		_dive_prone_timer = maxf(0.0, _dive_prone_timer - delta)
		_crouching = true
		_update_pose(delta)
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		if _dive_prone_timer <= 0.0 and _drone != null and is_instance_valid(_drone):
			# Scramble up and sprint to cover/sideways after hitting the dirt!
			var escape := _find_cover_direction()
			if escape != Vector3.ZERO:
				_begin_panic_sprint(escape, randf_range(1.4, 2.3))
			else:
				_panic_state = 2
				_panic_timer = randf_range(1.5, 2.4)
		return
	_crouching = (_panic_state == 2) or (_panic_state == 0 and ((_reload_timer > 0.0) or (_suppress_timer > 0.0) or _tactical_knee))
	_update_pose(delta)
	_update_panic(delta)
	if _panic_state != 0:
		_panic_step(delta)
		return
	_apply_squad_separation(delta)

	if not _can_engage():
		if _ew_gun_active:
			_clear_ew_rifle_beam()
		_burst_left = 0
		_tactical_knee = false
		_recover = maxf(_recover, 0.45)
		_patrol_step(delta)
		return

	if _reload_timer > 0.0:
		_set_locomotion(delta, 0.0)
		return
	var aligned := _aim_at_drone(delta)
	var crouched := _is_crouched_or_settling()
	if not aligned:
		_set_locomotion(delta, 0.0 if crouched else 1.2)
		return

	if _burst_left > 0:
		_set_locomotion(delta, 0.0)
		if not crouched:
			# Flanking: while a burst is walked onto the drone, the shooter
			# sidesteps so squads spread out instead of bunching on one line.
			_flank_timer -= delta
			if _flank_timer <= 0.0:
				_flank_timer = randf_range(0.9, 1.8)
				_flank_dir = _strafe_dir if randf() < 0.6 else -_strafe_dir
			var side := global_transform.basis.x * _flank_dir
			side.y = 0.0
			if side.length_squared() > 0.0001:
				side = side.normalized()
				var step := 1.4 * delta
				if _can_step(side, step):
					global_position += side * step
					_snap_to_ground()
					_set_locomotion(delta, 0.9)
		_shot_cd -= delta
		if _shot_cd <= 0.0:
			_fire()
			_burst_left -= 1
			# Suppressive fire occasionally doubles into a rapid 4-round burst.
			# Consume the extra round up front so the magazine never underflows.
			var heavy_burst := variant not in ["sniper", "shotgun"] and _mag_rounds >= 4 and _suppress_timer > 0.0 \
					and _distance <= 140.0 and _muzzle != null and randf() < 0.25
			_mag_rounds -= 1
			if heavy_burst:
				CombatSfxScript.play_mg_burst(get_parent(),
						_muzzle.global_position, -7.0)
				_mag_rounds -= 1
			_shot_cd = shot_interval
			if _mag_rounds <= 0:
				_burst_left = 0
				_mag_rounds = _mag_capacity
				_reload_timer = 1.75
				_recover = 1.9
				_tactical_knee = true
				CombatSfxScript.play_reload(get_parent(),
						global_position + Vector3.UP * 1.3, -14.0)
				if _detailed_rig != null:
					_detailed_rig.start_reload(1.75)
			elif _burst_left <= 0:
				_recover = randf_range(burst_pause_min, burst_pause_max)
				_strafe_timer = randf_range(0.65, 1.15)
				_strafe_dir = -_strafe_dir if randf() < 0.7 else _strafe_dir
				_tactical_knee = randf() < 0.38
				if _anim != null and _anim.get_animation_list().has("Walk"):
					_anim.play("Walk")
	else:
		if _strafe_timer > 0.0 and not crouched and not _demo_visual:
			_strafe_timer -= delta
			var side := global_transform.basis.x * _strafe_dir
			side.y = 0.0
			var moved := false
			if side.length_squared() > 0.001:
				side = side.normalized()
				var step_d := 2.15 * delta
				if _can_step(side, step_d):
					global_position += side * step_d
					moved = true
				else:
					_strafe_dir = -_strafe_dir
			_snap_to_ground()
			_set_locomotion(delta, 2.15 if moved else 0.0)
		else:
			_set_locomotion(delta, 0.0)
		_recover -= delta
		if _recover <= 0.0:
			_tactical_knee = false
			_burst_left = burst_shots
			_shot_cd = 0.0


## Assign a short back-and-forth patrol along `axis` (street direction).
func set_patrol(origin: Vector3, axis: Vector3, distance: float, speed: float) -> void:
	_patrol_active = true
	_patrol_origin = origin
	var flat := Vector3(axis.x, 0.0, axis.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	_patrol_axis = flat.normalized()
	# Per-soldier variation so coincident patrol assignments do not march
	# the whole squad in lockstep along one identical line.
	var lane_seed := absi(int(get_instance_id()))
	_patrol_range = maxf(0.5, distance) * (0.85 + 0.075 * float(lane_seed % 5))
	_patrol_speed = speed
	_patrol_dir = -1.0 if lane_seed % 2 == 1 else 1.0
	_patrol_avoid_side = -1.0 if (lane_seed % 3 == 0) else 1.0
	_patrol_avoid_timer = 0.0
	_patrol_avoid_dir = Vector3.ZERO
	_patrol_stuck_anchor = origin
	_patrol_stuck_timer = 0.0
	_patrol_recent_flips = 0
	_patrol_flip_window = 0.0


func _is_under_solid_roof(space: PhysicsDirectSpaceState3D, x: float, y: float, z: float) -> bool:
	if space == null or _roof_query == null:
		return false
	_roof_query.from = Vector3(x, y + 28.0, z)
	_roof_query.to = Vector3(x, y + 0.65, z)
	_roof_query.exclude = _ray_exclude
	var hit := space.intersect_ray(_roof_query)
	if hit.is_empty():
		return false
	var col := hit.get("collider") as Node
	if col == null:
		return true
	var nm := String(col.name).to_lower()
	# Allow walking under trees/foliage and ignore terrain/ground surfaces.
	if nm.contains("tree") or nm.contains("foliage") or nm.contains("terrain") \
			or nm.contains("ground") or nm.begins_with("apronandrunway") \
			or nm.contains("baseplane"):
		return false
	return true


func _can_step(move_dir: Vector3, step_len: float) -> bool:
	var flat_dir := Vector3(move_dir.x, 0.0, move_dir.z)
	if flat_dir.length_squared() < 0.0001:
		return false
	move_dir = flat_dir.normalized()
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var from := global_position + Vector3.UP * 1.15
	var to := from + move_dir * (step_len + 0.55)
	var bound := _map_bound()
	if absf(to.x) > bound or absf(to.z) > bound:
		return false
	var scene := _find_level_scene()
	var map := String(scene.get("frontline_map")) if (scene != null and scene.get("frontline_map") != null) else ""
	var has_ground_fn := scene != null and scene.has_method("_find_ground_y")
	if not map.is_empty():
		if map == "lis_forest_freestyle":
			var river_ground := TerrainQueryScript.FOREST_WATER_Y
			if has_ground_fn:
				river_ground = float(scene.call("_find_ground_y", to.x, to.z))
			if TerrainQueryScript.forest_is_water(to.x, to.z, river_ground):
				return false
		if map == "ruins":
			if to.x >= -480.0 and to.x <= 84.0 and absf(to.z - 224.0) < 13.0:
				return false
		if map != "airport" and map != "lis_forest_freestyle" and map != "oilrig" and map != "ruins":
			var cur_h := TerrainQueryScript.height_at(map, global_position.x, global_position.z)
			var next_h := TerrainQueryScript.height_at(map, to.x, to.z)
			var on_bridge := false
			if map == "industrial":
				on_bridge = absf(to.x) < 16.5 and absf(to.z + 170.0) < 22.0
				var riv_z := -170.0 + 10.0 * sin(to.x * 0.015)
				if not on_bridge and absf(to.z - riv_z) < 14.5 and next_h < -1.9 and next_h <= cur_h:
					return false
			elif map == "village":
				var rx40 := -140.0 + 18.0 * sin(40.0 * 0.011)
				var rx140 := -140.0 + 18.0 * sin(140.0 * 0.011)
				on_bridge = (absf(to.z - 40.0) < 8.5 and absf(to.x - rx40) < 28.0) \
						or (absf(to.z - 140.0) < 7.0 and absf(to.x - rx140) < 24.0)
			elif map == "promzona_plavni":
				var canal_z := 10.0 + 12.0 * sin(to.x * 0.012)
				on_bridge = (absf(to.x + 110.0) < 10.5 or absf(to.x - 110.0) < 10.5) \
						and absf(to.z - canal_z) < 25.0
				var canal_wl := TerrainQueryScript.water_level(map)
				if not on_bridge and canal_wl > -100.0 \
						and next_h < canal_wl + 0.35 and next_h <= cur_h:
					return false
			var wl := TerrainQueryScript.water_level(map)
			if not on_bridge and wl > -100.0:
				if next_h < wl + 0.34 and next_h <= cur_h:
					return false
	var has_fp_fn := scene != null and scene.has_method("_in_building_footprint")
	var cur_in_fp := bool(scene.call("_in_building_footprint", global_position.x, global_position.z, 0.85)) if has_fp_fn else false
	if has_fp_fn and not cur_in_fp:
		if bool(scene.call("_in_building_footprint", to.x, to.z, 0.85)):
			return false
	_ensure_ray_queries()
	_ray_exclude.clear()
	_ray_exclude.append(get_rid())
	if _drone != null and is_instance_valid(_drone) and _drone is CollisionObject3D:
		_ray_exclude.append((_drone as CollisionObject3D).get_rid())
	_step_query.collision_mask = 0xFFFFFFFF
	_step_side_query.collision_mask = 0xFFFFFFFF
	var right := Vector3(move_dir.z, 0.0, -move_dir.x).normalized()
	var authored_ground := has_ground_fn and (map == "airport" or map == "ruins" or map == "lis_forest_freestyle" or map == "oilrig")
	# Sub-step long AI-throttled moves (up to 1.8 m during 0.25 s panic sprint) so
	# soldiers never tunnel past thin building walls, containers or railings.
	var substeps := maxi(1, ceili(step_len / 0.45))
	var seg_step := step_len / float(substeps)
	var seg_x := global_position.x
	var seg_y := global_position.y
	var seg_z := global_position.z
	for si in range(substeps):
		var is_last := (si == substeps - 1)
		var nx := seg_x + move_dir.x * seg_step
		var nz := seg_z + move_dir.z * seg_step
		if has_fp_fn and not cur_in_fp:
			if bool(scene.call("_in_building_footprint", nx, nz, 0.80)):
				return false
		var look_extra := 0.65 if is_last else 0.15
		var probe_len := seg_step + look_extra
		var px := seg_x + move_dir.x * probe_len
		var pz := seg_z + move_dir.z * probe_len
		var ny := seg_y
		var py := seg_y
		if authored_ground:
			ny = float(scene.call("_find_ground_y", nx, nz))
			py = float(scene.call("_find_ground_y", px, pz))
			if absf(ny - seg_y) > maxf(0.85, seg_step * 0.85) or absf(py - seg_y) > maxf(0.95, probe_len * 0.85):
				return false
		# Probe knee (0.45 m), chest (1.30 m) and head (2.30 m) heights across center + shoulders
		# matching the 1.8x scaled visual soldier, ignoring walkable terrain slopes.
		for h_off: float in [0.45, 1.30, 2.30]:
			var base_o := Vector3(seg_x, seg_y + h_off, seg_z)
			var base_e := Vector3(px, py + h_off, pz)
			for side: float in [0.0, -0.48, 0.48]:
				_step_side_query.from = base_o + right * side
				_step_side_query.to = base_e + right * side
				_step_side_query.exclude = _ray_exclude
				var h := space.intersect_ray(_step_side_query)
				if not h.is_empty():
					var hn: Vector3 = h.get("normal", Vector3.UP)
					if absf(hn.y) < 0.70:
						return false
		if _nav_clearance_shape != null:
			var cur_xf := Transform3D(Basis.IDENTITY, Vector3(seg_x, seg_y + 1.50, seg_z))
			var cand_xf := Transform3D(Basis.IDENTITY, Vector3(nx, ny + 1.50, nz))
			if CharacterClearanceScript.step_blocked_by_obstacle(space, _body_overlap_query,
					_nav_clearance_shape, cur_xf, cand_xf, move_dir, _ray_exclude):
				return false
		seg_x = nx
		seg_y = ny
		seg_z = nz
	# Prevent soldiers outside buildings from slipping through open gaps/doorways
	# into hollow structures, containers, or canopies while still letting a unit
	# already underneath walk back out into open sky.
	if _is_under_solid_roof(space, seg_x, seg_y, seg_z) \
			or _is_under_solid_roof(space, seg_x + move_dir.x * 0.40, seg_y, seg_z + move_dir.z * 0.40):
		if not _is_under_solid_roof(space, global_position.x, global_position.y, global_position.z):
			return false
	return true


func _try_step_with_steer(dir: Vector3, step_dist: float) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return Vector3.ZERO
	flat = flat.normalized()
	for ang: float in [0.0, 0.65 * _strafe_dir, -0.65 * _strafe_dir,
			1.25 * _strafe_dir, -1.25 * _strafe_dir]:
		var cand := flat.rotated(Vector3.UP, ang)
		if _can_step(cand, step_dist):
			return cand
	return Vector3.ZERO


func _find_escape_direction(preferred_dir: Vector3, step_dist: float) -> Vector3:
	var flat := Vector3(preferred_dir.x, 0.0, preferred_dir.z)
	if flat.length_squared() < 0.0001:
		flat = -global_transform.basis.z
		flat.y = 0.0
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var s := _strafe_dir
	var probe := maxf(step_dist, 0.30)
	for ang: float in [0.0, 0.785398 * s, -0.785398 * s, 1.570796 * s, -1.570796 * s,
			2.356194 * s, -2.356194 * s, PI]:
		var cand := flat.rotated(Vector3.UP, ang)
		if _can_step(cand, probe):
			return cand
	return Vector3.ZERO


func _begin_panic_sprint(dir: Vector3, duration: float) -> void:
	_dive_prone_timer = 0.0
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		_panic_state = 2 if _role_evader else 0
		_panic_timer = randf_range(1.6, 2.6) if _role_evader else 0.0
		return
	_panic_dir = flat.normalized()
	_panic_state = 1
	_panic_timer = duration
	_panic_steer_lock = 0.0
	_panic_blocked_timer = 0.0
	_panic_steer_count = 0
	_panic_moved_dist = 0.0


func _find_cover_direction() -> Vector3:
	_has_cover_target = false
	var away := global_position - _drone.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	away = away.normalized()
	var world := get_world_3d()
	var space := world.direct_space_state if world != null else null
	var best_dir := Vector3.ZERO
	var best_score := -1.0e9
	var best_cover_pt := Vector3.ZERO
	var found_cover_pt := false
	var drone_pos := _drone.global_position
	_ensure_ray_queries()
	_ray_exclude.clear()
	_ray_exclude.append(get_rid())
	for i in range(10):
		var cand := away.rotated(Vector3.UP, TAU * float(i) / 10.0)
		if not _can_step(cand, 0.85):
			continue
		var score := cand.dot(away) * 1.4
		var cand_cover := false
		var cand_pt := Vector3.ZERO
		if space != null:
			for probe_d: float in [6.0, 13.0]:
				var sample := global_position + cand * probe_d + Vector3.UP * 1.35
				_los_query.from = sample
				_los_query.to = drone_pos
				_los_query.exclude = _ray_exclude
				var hit := space.intersect_ray(_los_query)
				if not hit.is_empty() and hit.get("collider") != _drone:
					score += 5.0 if probe_d < 8.0 else 3.2
					cand_cover = true
					cand_pt = global_position + cand * probe_d
					break
		score += randf_range(0.0, 0.5)
		if score > best_score:
			best_score = score
			best_dir = cand
			if cand_cover:
				best_cover_pt = cand_pt
				found_cover_pt = true
	if found_cover_pt:
		_cover_target = best_cover_pt
		_has_cover_target = true
	if best_dir == Vector3.ZERO:
		best_dir = _find_escape_direction(away, 0.35)
	return best_dir


## Idle riflemen that have no patrol advance on an armed drone in a jog, weaving
## around obstacles, and stop at ~32 m to take a firing position.  Legs animate
## through _set_locomotion like every other move.
func _advance_on_drone(delta: float) -> bool:
	if _advance_block_cd > 0.0:
		_advance_block_cd = maxf(0.0, _advance_block_cd - delta)
		return false
	if _drone == null or not is_instance_valid(_drone):
		return false
	var controller := _drone.get_node_or_null("FlightController") as FlightController
	if controller == null or not controller.state_armed:
		return false
	var to_drone := _drone.global_position - global_position
	to_drone.y = 0.0
	var flat := to_drone.length()
	var stop_dist := 26.0 if _tactic_role == 0 else (40.0 if _tactic_role == 3 else 34.0)
	if flat > 185.0 or flat < stop_dist:
		return false
	var base_dir := to_drone / maxf(flat, 0.001)
	# Flankers & squads fan out on angled vectors instead of converging into a single clump.
	var flank_ang := _flank_angle if flat < 95.0 else _flank_angle * 0.45
	var dir := base_dir.rotated(Vector3.UP, flank_ang).normalized()
	var desired_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 5.0, 0.0, 1.0))
	if absf(angle_difference(rotation.y, desired_yaw)) > 0.5:
		_set_locomotion(delta, 0.0)
		return true
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var adv_spd := 4.7 if _tactic_role == 0 else 3.8
	var step := adv_spd * delta
	var moved := false
	var chosen := _try_step_with_steer(forward, step)
	if chosen != Vector3.ZERO:
		global_position += chosen * step
		moved = true
	else:
		_strafe_dir = -_strafe_dir
		_flank_angle = -_flank_angle
		_advance_block_cd = 0.85
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		return false
	if moved:
		_apply_squad_separation(delta)
	_snap_to_ground()
	_set_locomotion(delta, adv_spd if moved else 0.0)
	return true


func _apply_squad_separation(delta: float) -> void:
	if get_tree() == null:
		return
	var push := Vector3.ZERO
	for other in _cached_group("enemy_infantry"):
		if other == self or not is_instance_valid(other) or not (other is Node3D) \
				or other.get("is_destroyed") == true:
			continue
		var diff := global_position - (other as Node3D).global_position
		diff.y = 0.0
		var d2 := diff.length_squared()
		# Keep riflemen spread in an 8.5 m skirmish line so squads never bunch up.
		if d2 > 0.001 and d2 < 72.25:
			var d := sqrt(d2)
			push += (diff / d) * (8.5 - d)
	for veh in _cached_group("vehicle"):
		if veh == null or not is_instance_valid(veh) or not (veh is Node3D) \
				or veh.get("is_destroyed") == true:
			continue
		var vdiff := global_position - (veh as Node3D).global_position
		vdiff.y = 0.0
		var vd2 := vdiff.length_squared()
		if vd2 > 0.001 and vd2 < 110.25:
			var vd := sqrt(vd2)
			push += (vdiff / vd) * (10.5 - vd) * 1.35
	if push.length_squared() > 0.0001:
		var sep_dir := push.normalized()
		var sep_step := minf(push.length() * 1.5 * delta, 3.0 * delta)
		if _can_step(sep_dir, sep_step):
			global_position += sep_dir * sep_step


func _pick_open_patrol_axis() -> Vector3:
	var best_dir := Vector3.ZERO
	var best_score := -1.0
	var seed_off := fmod(float(absi(get_instance_id())) * 0.37, TAU)
	for i in range(8):
		var ang := seed_off + TAU * float(i) / 8.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		if not _can_step(d, 0.12) or not _can_step(d, 0.35):
			continue
		var score := 1.0
		for probe_r: float in [1.4, 3.0, 5.2]:
			if _can_step(d, probe_r):
				score += 1.0
			else:
				break
		if _can_step(-d, 0.65):
			score += 0.5
		if score > best_score:
			best_score = score
			best_dir = d
	return best_dir


func _unstick_from_overlap() -> bool:
	var scene := _find_level_scene()
	var world := get_world_3d()
	if scene == null or world == null or world.direct_space_state == null:
		return false
	var space := world.direct_space_state
	var excl: Array[RID] = [get_rid()]
	var prev_pos := global_position
	for r: float in [1.8, 3.2, 5.2, 8.0, 12.0]:
		for i in range(12):
			var ang := TAU * float(i) / 12.0
			var cand := prev_pos + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
			var opened := open_spawn(scene, space, cand, excl)
			if opened.is_finite():
				global_position = opened
				if _pick_open_patrol_axis() != Vector3.ZERO:
					return true
				global_position = prev_pos
	if scene.has_method("_open_infantry_position"):
		var safe_p: Vector3 = scene.call("_open_infantry_position", prev_pos)
		if safe_p.is_finite() and safe_p.distance_to(prev_pos) < 35.0:
			global_position = safe_p
			if _pick_open_patrol_axis() != Vector3.ZERO:
				return true
			global_position = prev_pos
	return false


func _reanchor_open_patrol() -> void:
	_patrol_reanchor_strikes += 1
	var open_axis := _pick_open_patrol_axis()
	if open_axis == Vector3.ZERO or _patrol_reanchor_strikes >= 2:
		if _unstick_from_overlap():
			_patrol_reanchor_strikes = 0
			open_axis = _pick_open_patrol_axis()
	if open_axis != Vector3.ZERO:
		_patrol_origin = global_position
		_patrol_axis = open_axis
		_patrol_dir = 1.0
		_patrol_avoid_timer = 0.0
		_patrol_pause_timer = 0.0
		_patrol_flip_cd = 1.2
		_patrol_recent_flips = 0
		_patrol_flip_window = 0.0
		_patrol_stuck_anchor = global_position
		_patrol_stuck_timer = 0.0
	else:
		_patrol_pause_timer = 0.9


func _patrol_step(delta: float) -> void:
	if _patrol_flip_cd > 0.0:
		_patrol_flip_cd = maxf(0.0, _patrol_flip_cd - delta)
	if _is_crouched_or_settling():
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		return
	if not _patrol_active or _demo_visual:
		_scan_phase += delta * 0.85
		if _detailed_rig != null:
			_detailed_rig.set_look_yaw(sin(_scan_phase) * 0.35)
		if not _demo_visual and _advance_on_drone(delta):
			return
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		return
	if _advance_on_drone(delta):
		return
	if _patrol_pause_timer > 0.0:
		_patrol_pause_timer = maxf(0.0, _patrol_pause_timer - delta)
		_scan_phase += delta * 0.85
		if _detailed_rig != null:
			_detailed_rig.set_look_yaw(sin(_scan_phase) * 0.35)
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		return
	# Patrol oscillation / stuck watchdog: re-anchor to an open corridor if
	# pinned between obstacles (e.g. trees, rocks, walls) instead of ping-ponging.
	if _patrol_stuck_anchor == Vector3.ZERO:
		_patrol_stuck_anchor = global_position
	_patrol_flip_window += delta
	if _patrol_flip_window >= 5.0:
		_patrol_flip_window = 0.0
		_patrol_recent_flips = 0
	var anchor_dist := Vector2(global_position.x - _patrol_stuck_anchor.x,
			global_position.z - _patrol_stuck_anchor.z).length()
	if anchor_dist > 1.35:
		_patrol_stuck_anchor = global_position
		_patrol_stuck_timer = 0.0
		_patrol_reanchor_strikes = 0
	else:
		_patrol_stuck_timer += delta
	if _patrol_recent_flips >= 3 or _patrol_stuck_timer >= 3.5:
		_reanchor_open_patrol()

	var along := (global_position - _patrol_origin).dot(_patrol_axis)
	if along >= _patrol_range and _patrol_dir > 0.0:
		_patrol_dir = -1.0
		_patrol_avoid_timer = 0.0
	elif along <= -_patrol_range and _patrol_dir < 0.0:
		_patrol_dir = 1.0
		_patrol_avoid_timer = 0.0

	var base_dir := _patrol_axis * _patrol_dir
	var step_dir := base_dir
	if _patrol_avoid_timer > 0.0:
		_patrol_avoid_timer = maxf(0.0, _patrol_avoid_timer - delta)
		if _patrol_avoid_dir.length_squared() > 0.01:
			if _patrol_avoid_timer < 0.45 and _can_step(base_dir, 0.85):
				_patrol_avoid_timer = 0.0
			else:
				step_dir = _patrol_avoid_dir

	var desired_yaw := atan2(-step_dir.x, -step_dir.z)
	var yaw_diff := absf(angle_difference(rotation.y, desired_yaw))
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 7.5, 0.0, 1.0))
	if _detailed_rig != null:
		_detailed_rig.set_aim_pitch(0.0)
		_detailed_rig.set_look_yaw(0.0)
	elif _pitch != null:
		_pitch.rotation.x = lerp_angle(_pitch.rotation.x, 0.0, clampf(delta * 4.0, 0.0, 1.0))
	if yaw_diff > 0.42:
		_set_locomotion(delta, 0.0)
		_snap_to_ground()
		return
	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	else:
		forward = step_dir
	var step_dist := _patrol_speed * delta
	var moved := false
	if _can_step(forward, step_dist):
		global_position += forward * step_dist
		moved = true
	else:
		# Steer smoothly around small obstacles (tree trunks, rocks, props) first
		# instead of flipping 180 deg or freezing in place.
		var detour := Vector3.ZERO
		var s := _patrol_avoid_side
		for ang_deg: float in [38.0 * s, -38.0 * s, 72.0 * s, -72.0 * s, 102.0 * s, -102.0 * s]:
			var cand := base_dir.rotated(Vector3.UP, deg_to_rad(ang_deg)).normalized()
			if _can_step(cand, step_dist) and _can_step(cand, maxf(step_dist, 0.45)):
				detour = cand
				_patrol_avoid_side = 1.0 if ang_deg >= 0.0 else -1.0
				break
		if detour != Vector3.ZERO:
			_patrol_avoid_dir = detour
			_patrol_avoid_timer = 0.95
			global_position += detour * step_dist
			moved = true
		else:
			var at_endpoint := absf(along) >= _patrol_range * 0.85
			var reverse_dir := -base_dir
			if not at_endpoint and _patrol_flip_cd <= 0.0 and _can_step(reverse_dir, maxf(step_dist, 0.35)):
				_patrol_dir = -_patrol_dir
				_patrol_avoid_timer = 0.0
				_patrol_flip_cd = 1.2
				_patrol_recent_flips += 1
			else:
				_reanchor_open_patrol()
	_snap_to_ground()
	_set_locomotion(delta, _patrol_speed if moved else 0.0)


## Continuous reactive threat response: ~55% of soldiers scatter away and look
## for LOS-breaking cover when an armed drone closes in; ~45% stand/strafe and
## fire upward, dodging sideways only if the drone dives right at them (<16 m).
func _update_panic(delta: float = 0.016) -> void:
	if _disabled or panic_range <= 0.0:
		return
	if _drone == null or not is_instance_valid(_drone):
		return
	var controller := _drone.get_node_or_null("FlightController") as FlightController
	if controller == null or not controller.state_armed:
		_panic_checked = false
		return
	_threat_eval_timer -= delta
	if _threat_eval_timer > 0.0:
		return
	_threat_eval_timer = 0.22
	var dist := global_position.distance_to(_drone.global_position)
	var eval_range := maxf(panic_range, 78.0)
	if dist > eval_range:
		_panic_checked = false
		return
	var aware := _los_clear or dist <= 42.0
	if not aware:
		return
	if _panic_state == 2:
		# If the player flanks into close range with LOS, break cover and relocate!
		if _los_clear and dist <= 26.0 and _role_evader:
			var relocate := _find_cover_direction()
			if relocate != Vector3.ZERO:
				_begin_panic_sprint(relocate, randf_range(1.4, 2.5))
		return
	if _panic_state != 0:
		return
	# Hit the dirt (real dive-prone) if a drone swoops directly overhead or dives at a survivor!
	if _dive_cooldown <= 0.0 and ((_tactic_role == 2 and dist <= 28.0) or (dist <= 15.5 and randf() < 0.55)):
		_panic_state = 0
		_panic_timer = 0.0
		_has_cover_target = false
		_dive_prone_timer = randf_range(2.1, 3.5)
		_dive_cooldown = randf_range(6.0, 9.5)
		_burst_left = 0
		_try_callout()
		_alert_group(global_position)
		return
	if _tactic_role == 1 or (_tactic_role == 2 and dist <= 62.0):
		var cover_dir := _find_cover_direction()
		if cover_dir != Vector3.ZERO:
			_begin_panic_sprint(cover_dir, randf_range(1.8, 3.2))
		else:
			_panic_state = 2
			_panic_timer = randf_range(1.6, 2.6)
		_try_callout()
		_alert_group(global_position)
	elif dist <= 26.0:
		# Flankers & AA hunters dash sideways or drop to a knee to evade a diving drone.
		var to_d := _drone.global_position - global_position
		to_d.y = 0.0
		var side := Vector3(-to_d.z, 0.0, to_d.x)
		if side.length_squared() < 0.01:
			side = Vector3.RIGHT
		_has_cover_target = false
		var dash_dir := side.normalized() * _strafe_dir
		_strafe_dir = -_strafe_dir
		var clear_dash := _find_escape_direction(dash_dir, 0.35)
		if clear_dash != Vector3.ZERO:
			_begin_panic_sprint(clear_dash, randf_range(1.0, 1.65))
		_tactical_knee = (_tactic_role == 3) or clear_dash == Vector3.ZERO


func _panic_step(delta: float) -> void:
	if _panic_state == 1:
		_panic_timer -= delta
		if _panic_steer_lock > 0.0:
			_panic_steer_lock = maxf(0.0, _panic_steer_lock - delta)
		if _panic_dir.length_squared() < 0.0001:
			_panic_state = 2 if _role_evader else 0
			_panic_timer = randf_range(1.6, 2.6) if _role_evader else 0.0
			_set_locomotion(delta, 0.0)
			return
		if _panic_steer_lock <= 0.0 and _drone != null and is_instance_valid(_drone) \
				and _los_clear and global_position.distance_to(_drone.global_position) < 12.0:
			var away := global_position - _drone.global_position
			away.y = 0.0
			# Ignore overhead hover (<2 m horizontal) and never pull _panic_dir into a wall.
			if away.length_squared() > 4.0:
				var away_n := away.normalized()
				if _can_step(away_n, maxf(scatter_speed * delta * 2.5, 0.30)):
					var blended := _panic_dir.lerp(away_n, clampf(delta * 4.0, 0.0, 1.0))
					if blended.length_squared() > 0.0001:
						_panic_dir = blended.normalized()
		var desired_yaw := atan2(-_panic_dir.x, -_panic_dir.z)
		var yaw_diff := absf(angle_difference(rotation.y, desired_yaw))
		rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 10.0, 0.0, 1.0))
		if _detailed_rig != null:
			_detailed_rig.set_aim_pitch(0.0)
		elif _pitch != null:
			_pitch.rotation.x = lerp_angle(_pitch.rotation.x, 0.0,
					clampf(delta * 4.0, 0.0, 1.0))
		var moved := false
		var abort_sprint := false
		if yaw_diff < 1.05:
			var forward := -global_transform.basis.z
			forward.y = 0.0
			if forward.length_squared() > 0.0001:
				forward = forward.normalized()
			var step_dist := scatter_speed * delta
			var chosen := _try_step_with_steer(forward, step_dist)
			if chosen != Vector3.ZERO:
				global_position += chosen * step_dist
				_panic_dir = chosen
				_panic_blocked_timer = 0.0
				_panic_moved_dist += step_dist
				if _panic_moved_dist >= 0.6:
					_panic_steer_count = 0
				moved = true
			else:
				_panic_steer_count += 1
				_panic_blocked_timer += delta
				var escape := Vector3.ZERO
				if _panic_steer_count <= 2 and _panic_blocked_timer < 0.45:
					escape = _find_escape_direction(_panic_dir, step_dist)
				if escape != Vector3.ZERO:
					_panic_dir = escape
					_panic_steer_lock = 0.85
					_panic_moved_dist = 0.0
				else:
					abort_sprint = true
		if moved:
			_apply_squad_separation(delta)
		_snap_to_ground()
		_set_locomotion(delta, scatter_speed if moved else 0.0)
		if abort_sprint or _panic_timer <= 0.0 or (_has_cover_target and global_position.distance_to(_cover_target) < 2.2):
			_has_cover_target = false
			if _role_evader:
				_panic_state = 2
				_panic_timer = randf_range(1.8, 3.2)
			else:
				_panic_state = 0
		return
	# Cover crouch: peek and fire upward bursts if clear LOS exists while crouched behind cover.
	_panic_timer -= delta
	_snap_to_ground()
	_set_locomotion(delta, 0.0)
	if _can_engage() and _reload_timer <= 0.0:
		if _aim_at_drone(delta):
			_shot_cd -= delta
			if _shot_cd <= 0.0:
				_fire()
				_shot_cd = shot_interval * 1.35
	if _panic_timer <= 0.0:
		_panic_state = 0


const INFANTRY_MAP_BOUND := 152.0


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


func _map_bound() -> float:
	var scene := _find_level_scene()
	if scene != null and scene.get("MAP_GROUND_SAFE") != null:
		return maxf(INFANTRY_MAP_BOUND, (float(scene.get("MAP_GROUND_SAFE")) if scene.get("MAP_GROUND_SAFE") != null else 0.0) - 10.0)
	return INFANTRY_MAP_BOUND


func _clamp_to_map_bounds() -> void:
	var bound := _map_bound()
	if absf(global_position.x) > bound or absf(global_position.z) > bound:
		global_position.x = clampf(global_position.x, -bound, bound)
		global_position.z = clampf(global_position.z, -bound, bound)
		_patrol_dir = -_patrol_dir
		_strafe_dir = -_strafe_dir
		_flank_dir = -_flank_dir
		_panic_dir = -_panic_dir


# Validate the final spawn after lane offsets and squad separation, never the original hint.
static func open_spawn(level: Node, space: PhysicsDirectSpaceState3D, hint: Vector3,
		exclude: Array[RID] = []) -> Vector3:
	if level.has_method("_is_ground_spot_clear") and not level.call("_is_ground_spot_clear", hint.x, hint.z):
		return Vector3.INF
	if level.has_method("_in_building_footprint") and level.call("_in_building_footprint", hint.x, hint.z, 1.2):
		return Vector3.INF
	var expected := hint.y
	if level.has_method("_find_ground_y"):
		expected = float(level.call("_find_ground_y", hint.x, hint.z))
	var ray := PhysicsRayQueryParameters3D.create(Vector3(hint.x, 400.0, hint.z),
			Vector3(hint.x, expected - 1.0, hint.z), 1, exclude)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.90:
		return Vector3.INF
	var ground: Vector3 = hit.position
	var body := hit.collider as Node
	var surface := String(body.name).to_lower() if body != null else ""
	var is_ruins_ground: bool = surface == "ruinsstructuralcollision" \
			and str(level.get("frontline_map")) == "ruins" and ground.y <= 0.65
	var is_airport_ground: bool = surface.begins_with("apronandrunway") \
			and str(level.get("frontline_map")) == "airport"
	if not is_ruins_ground and not is_airport_ground:
		for token in ["roof", "foundation", "concrete", "building", "block", "bunker", "wall", "structuralcollision", "hangar", "warehouse", "section", "ruins_stone", "bridge", "trestle", "overpass", "container", "contextblocks", "canopy", "wreck", "mast", "car", "barrier"]:
			if surface.contains(token):
				return Vector3.INF
	if absf(ground.y - expected) > 0.32:
		return Vector3.INF
	var volume := CylinderShape3D.new()
	volume.radius = 0.68
	volume.height = 2.40
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = volume
	clearance.collision_mask = 1
	clearance.exclude = exclude
	clearance.transform.origin = ground + Vector3.UP * 1.45
	if not space.intersect_shape(clearance, 1).is_empty():
		return Vector3.INF
	for offset in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var sample: Vector3 = ground + offset * 0.78
		ray.from = sample + Vector3.UP * 0.5
		ray.to = sample - Vector3.UP * 0.5
		var edge := space.intersect_ray(ray)
		if edge.is_empty() or absf((edge.position as Vector3).y - ground.y) > 0.24:
			return Vector3.INF
	return ground


func _snap_to_ground() -> void:
	_clamp_to_map_bounds()
	# Frontline maps have an analytic height field.  A downward ray from a
	# soldier standing next to a warehouse can hit its roof, which is why some
	# infantrymen were walking on top of buildings.
	var scene := _find_level_scene()
	if scene != null and scene.get("frontline_map") != null:
		var map := String(scene.get("frontline_map"))
		if map == "airport" or map == "lis_forest_freestyle" or map == "oilrig" or map == "ruins":
			# Same fix as vehicle.gd: authored GLB colliders override the
			# procedural height field, so raycast via _find_ground_y().
			var gy := 0.12
			if scene.has_method("_find_ground_y"):
				gy = float(scene.call("_find_ground_y",
						global_position.x, global_position.z))
			global_position.y = gy
			return
		if not map.is_empty():
			if map == "promzona_plavni":
				var canal_z := 10.0 + 12.0 * sin(global_position.x * 0.012)
				var on_bridge := (absf(global_position.x + 110.0) < 10.5 \
						or absf(global_position.x - 110.0) < 10.5) \
						and absf(global_position.z - canal_z) < 25.0
				if on_bridge:
					global_position.y = maxf(1.15, TerrainQueryScript.height_at(
							map, global_position.x, global_position.z))
					return
			global_position.y = TerrainQueryScript.height_at(map,
					global_position.x, global_position.z)
			return
	if (Engine.get_physics_frames() + abs(get_instance_id())) % 3 != 0:
		return
	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return
	_ensure_ray_queries()
	_ray_exclude.clear()
	_ray_exclude.append(get_rid())
	if _drone is CollisionObject3D:
		_ray_exclude.append((_drone as CollisionObject3D).get_rid())
	for node in _cached_group("combat_target"):
		if is_instance_valid(node) and node is CollisionObject3D:
			_ray_exclude.append((node as CollisionObject3D).get_rid())
	for node in _cached_group("vehicle"):
		if is_instance_valid(node) and node is CollisionObject3D:
			_ray_exclude.append((node as CollisionObject3D).get_rid())
	_ground_query.from = Vector3(global_position.x, global_position.y + 1.8, global_position.z)
	_ground_query.to = Vector3(global_position.x, global_position.y - 25.0, global_position.z)
	_ground_query.exclude = _ray_exclude
	var hit := space.intersect_ray(_ground_query)
	if not hit.is_empty():
		global_position.y = (hit["position"] as Vector3).y


func _is_crouched_or_settling() -> bool:
	if _crouching or _prone_pose > 0.08:
		return true
	return _detailed_rig != null and _detailed_rig.is_crouching_blend() > 0.08


func _update_pose(delta: float) -> void:
	var target := 1.0 if _crouching else 0.0
	_prone_pose = move_toward(_prone_pose, target, delta * 6.5)
	var dive_target := 1.0 if _dive_prone_timer > 0.0 else 0.0
	_dive_blend = move_toward(_dive_blend, dive_target, delta * 7.5)
	if _collision_box != null and _collision_node != null:
		var h := lerpf(2.75, 1.55, _prone_pose)
		var cy := lerpf(1.68, 0.92, _prone_pose)
		_collision_box.size.y = lerpf(h, 0.72, _dive_blend)
		_collision_node.position.y = lerpf(cy, 0.42, _dive_blend)
	if _using_proxy:
		return
	if _detailed_rig != null:
		_detailed_rig.set_crouch(_crouching)
	if _model != null and is_instance_valid(_model):
		if _detailed_rig != null:
			_model.rotation.x = lerpf(_run_lean_x, -1.38, _dive_blend)
			_model.rotation.z = lerpf(_run_bank_z, 0.16 * _strafe_dir, _dive_blend)
			_model.position.y = lerpf(_sprint_bob_y, 0.24, _dive_blend)
		else:
			_model.rotation.x = -1.35 * maxf(_prone_pose, _dive_blend) + _run_lean_x * (1.0 - _dive_blend)
			_model.rotation.z = _run_bank_z


## Audio is a presentation layer: never spawn 3D voices for soldiers the
## player cannot possibly hear.  Falls back to silence when no camera is active.
func _sfx_camera_near(radius: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	return global_position.distance_squared_to(cam.global_position) < radius * radius


## Rate-limited terse squad alert. Both a per-unit and a global cooldown apply.
func _try_callout() -> void:
	var now := Time.get_ticks_msec()
	if _callout_cd > 0.0 or now - _last_callout_ms < 1800:
		return
	if not _sfx_camera_near(140.0):
		return
	_callout_cd = randf_range(2.4, 4.0)
	_last_callout_ms = now
	CombatSfxScript.play_infantry_callout(self,
			global_position + Vector3.UP * 1.6, -9.0, randi() % 3)


func _set_locomotion(delta: float, speed: float) -> void:
	if _visuals:
		var offset := global_position - _step_origin
		speed = minf(12.0, Vector2(offset.x, offset.z).length() / maxf(delta, 0.001))
		if _detailed_rig:
			_detailed_rig.field_speed = speed / maxf(global_basis.y.length(), 0.01)
		else:
			_breath += delta * 2.65
			_flinch = move_toward(_flinch, 0.0, delta * 5.0)
	if speed > 0.35 and _panic_state != 2:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = lerpf(0.46, 0.28, clampf(speed / 5.0, 0.0, 1.0))
			if _sfx_camera_near(85.0):
				CombatSfxScript.play_footstep(self,
						global_position + Vector3.UP * 0.12, -12.0)
	else:
		_step_timer = 0.0
	var target_stride := clampf(speed / 2.2, 0.0, 1.45)
	_stride = lerpf(_stride, target_stride, clampf(delta * 7.5, 0.0, 1.0))
	if _stride > 0.01 or target_stride > 0.01:
		_walk_phase += delta * (speed * 3.4 if _visuals else (2.0 + speed * 3.4))
	var sprint_w := clampf((speed - 1.2) / 5.0, 0.0, 1.0) * (1.0 - _prone_pose)
	var yaw_rate := angle_difference(_prev_inf_yaw, rotation.y) / maxf(delta, 0.004)
	_prev_inf_yaw = rotation.y
	var desired_lean := -0.24 * sprint_w - 0.10 * _prone_pose
	var desired_bank := clampf(yaw_rate * 0.075, -0.18, 0.18) + sin(_walk_phase) * 0.065 * sprint_w
	_run_lean_x = lerpf(_run_lean_x, desired_lean, clampf(delta * 8.5, 0.0, 1.0))
	_run_bank_z = lerpf(_run_bank_z, desired_bank, clampf(delta * 8.5, 0.0, 1.0))
	_sprint_bob_y = lerpf(_sprint_bob_y, absf(sin(_walk_phase)) * 0.095 * sprint_w, clampf(delta * 10.0, 0.0, 1.0))
	if _mobile_visual_lod_enabled() and (_using_proxy \
			or (_distance > 125.0 and _model != null and not _model.visible)):
		return
	if _detailed_rig != null and not _using_proxy:
		_detailed_rig.set_walk(_walk_phase, _stride)
		return
	if _model == null or not is_instance_valid(_model):
		return
	if _stride <= 0.01:
		if _hip_l != null:
			_hip_l.rotation.x = 0.0
		if _hip_r != null:
			_hip_r.rotation.x = 0.0
		if _knee_l != null:
			_knee_l.rotation.x = 0.0
		if _knee_r != null:
			_knee_r.rotation.x = 0.0
		_model.position.y = 0.012 * sin(_breath) if _visuals else 0.0
		if _visuals:
			_model.rotation.z = _flinch * 0.14
		return
	var swing := sin(_walk_phase)
	var amplitude := lerpf(0.0, 0.55, _stride)
	if _hip_l != null:
		_hip_l.rotation.x = swing * amplitude
	if _hip_r != null:
		_hip_r.rotation.x = -swing * amplitude
	# Lower leg bends backward (-rotation.x moves lower leg toward +Z) during swing recovery.
	if _knee_l != null:
		_knee_l.rotation.x = -maxf(0.0, -swing) * lerpf(0.0, 0.85, _stride)
	if _knee_r != null:
		_knee_r.rotation.x = -maxf(0.0, swing) * lerpf(0.0, 0.85, _stride)
	_model.position.y = absf(sin(_walk_phase)) * 0.045 * _stride * (1.0 - _prone_pose)


func _can_engage() -> bool:
	if _combat != null and _combat.has_method("can_take_damage"):
		if not bool(_combat.call("can_take_damage")):
			return false
	if _convoy_target != null and is_instance_valid(_convoy_target) \
			and not (_convoy_target.get("is_destroyed") == true):
		return _los_clear and _distance <= detect_range and _distance > 3.5
	if _drone == null or not is_instance_valid(_drone):
		return false
	var controller := _drone.get_node_or_null("FlightController") as FlightController
	if controller == null or not controller.state_armed:
		if variant == "ew_rifle":
			_clear_ew_rifle_beam()
		return false
	var ok := _los_clear and _distance <= maxf(_eff_detect_range, detect_range) and _distance > 3.5
	if variant == "ew_rifle" and not ok:
		_clear_ew_rifle_beam()
	return ok


func _has_clear_los(from: Vector3, target: Vector3, target_node: Node) -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	# Beyond 120 m the firing line barely changes between frames: reuse the last
	# result for ~1/6 s rather than paying for a raycast on every physics tick.
	var far := from.distance_to(target) > 120.0
	var now := Time.get_ticks_msec()
	if far and target_node == _far_los_target and now - _far_los_at_ms < 167:
		return _far_los_clear
	_ensure_ray_queries()
	_ray_exclude.clear()
	_ray_exclude.append(get_rid())
	_los_query.from = from
	_los_query.to = target
	_los_query.exclude = _ray_exclude
	var hit := space.intersect_ray(_los_query)
	var clear := false
	if hit.is_empty():
		clear = true
	elif hit.get("collider") == target_node:
		clear = true
	else:
		var point: Vector3 = hit.get("position", target)
		clear = from.distance_to(point) >= from.distance_to(target) - 0.8
	if far:
		_far_los_target = target_node
		_far_los_at_ms = now
		_far_los_clear = clear
	return clear


func _update_target() -> void:
	_los_clear = false
	_convoy_target = null
	_radar_cued = false
	_eff_detect_range = detect_range
	var director := BattlefieldDirectorScript.find_in_tree(self)
	if director != null:
		var cue := director.query_shared_target(global_position)
		if not cue.is_empty():
			_radar_cued = true
			_eff_detect_range = detect_range * float(cue.get("range_mult", 1.18))
	var eye_h := lerpf(2.58, 1.38, _prone_pose)
	var from := global_position + Vector3.UP * eye_h
	if _drone != null and is_instance_valid(_drone):
		_distance = global_position.distance_to(_drone.global_position)
		var smoke_blocked := director != null and director.is_los_obscured_by_smoke(from, _drone.global_position, false)
		if not smoke_blocked and _distance <= _eff_detect_range and _has_clear_los(from, _drone.global_position, _drone):
			var fc := _drone.get_node_or_null("FlightController") as FlightController
			if fc != null and fc.state_armed:
				_los_clear = true
				_try_callout()
				return
	else:
		_distance = 1e9
	if variant == "ew_rifle":
		_clear_ew_rifle_beam()
	if get_tree() != null:
		for node in _cached_group("escort_convoy"):
			var convoy := node as Node3D
			if convoy == null or not is_instance_valid(convoy) \
					or convoy.get("is_destroyed") == true:
				continue
			var d := global_position.distance_to(convoy.global_position)
			if d <= detect_range and _has_clear_los(from, convoy.global_position + Vector3.UP * 1.1, convoy):
				_convoy_target = convoy
				_distance = d
				_los_clear = true
				_try_callout()
				return


func _aim_at_drone(delta: float) -> bool:
	var tgt := _convoy_target if (_convoy_target != null and is_instance_valid(_convoy_target)) else _drone
	if tgt == null or not is_instance_valid(tgt):
		return false
	var target_pos := tgt.global_position + (Vector3.UP * 1.1 if tgt == _convoy_target else Vector3.ZERO)
	var to := target_pos - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length_squared() < 0.36:
		# Target is almost directly overhead: keep current yaw instead of whipping 180 deg.
		var overhead_pitch := 1.42
		if _detailed_rig != null and not _using_proxy:
			_detailed_rig.set_aim_pitch(overhead_pitch)
		elif _pitch != null:
			_pitch.rotation.x = lerp_angle(_pitch.rotation.x, overhead_pitch,
					clampf(delta * 6.5, 0.0, 1.0))
		return true
	var desired_yaw := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 7.5, 0.0, 1.0))
	var desired_pitch := clampf(atan2(to.y - 2.22, flat.length()), -0.22, 1.42)
	if _detailed_rig != null and not _using_proxy:
		_detailed_rig.set_aim_pitch(desired_pitch)
	elif _pitch != null:
		_pitch.rotation.x = lerp_angle(_pitch.rotation.x, desired_pitch,
				clampf(delta * 6.5, 0.0, 1.0))
	return absf(angle_difference(rotation.y, desired_yaw)) < 0.28


func _small_arm() -> AATracer.Round:
	match variant:
		"heavy": return AATracer.Round.MACHINE_GUN
		"sniper": return AATracer.Round.SNIPER
		"shotgun": return AATracer.Round.BUCKSHOT
		_: return AATracer.Round.RIFLE


func _fire_buckshot(origin: Vector3, dir: Vector3, acc_scale: float, amount: float) -> void:
	# A jittered disk perpendicular to the barrel gives the same cone at any elevation.
	var axis := Vector3.FORWARD if absf(dir.y) > 0.98 else Vector3.UP
	var right := dir.cross(axis).normalized()
	var up := right.cross(dir)
	var phase := randf() * TAU
	for i in PELLETS:
		var angle := phase + float(i) * 2.4 + randf_range(-0.24, 0.24)
		var radius := sqrt((float(i) + randf()) / PELLETS) * 0.055 / acc_scale
		var pellet_dir := (dir + (right * cos(angle) + up * sin(angle)) * radius).normalized()
		TracerScript.fire_enemy(get_parent(), origin, pellet_dir, tracer_speed, amount, self,
				AATracer.Round.BUCKSHOT, null, ["aa_tracer", "shotgun_pellet"])


func _fire() -> void:
	if _muzzle == null:
		return
	if variant == "ew_rifle":
		if _convoy_target != null or not is_instance_valid(_drone):
			return
		if _net_cooldown <= 0.0 and not _demo_miss and CaptureNet.launch(self, _drone, _muzzle.global_position, _combat):
			_net_cooldown = 6.0
			if _detailed_rig != null:
				_detailed_rig.kick()
		_emit_ew_rifle_beam()
		return
	if _detailed_rig != null:
		_detailed_rig.kick()
	if (not _mobile_visual_lod_enabled() or (not _using_proxy \
			and _model != null and _model.visible)) \
			and _anim != null and _anim.get_animation_list().has("Fire"):
		_anim.play("Fire")
	var muzzle_pos := _muzzle.global_position
	var target: Vector3 = muzzle_pos - global_transform.basis.z * 50.0
	var shooting_convoy: bool = _convoy_target != null and is_instance_valid(_convoy_target) \
			and not (_convoy_target.get("is_destroyed") == true)
	if shooting_convoy:
		target = _convoy_target.global_position + Vector3.UP * 1.1
	elif _drone != null and is_instance_valid(_drone):
		var lead := (_distance / tracer_speed) * (0.94 if variant == "sniper" else 0.7)
		target = _drone.global_position + _drone.linear_velocity * lead
	if _demo_miss:
		target += global_transform.basis.x.normalized() * 1.15
	var dir := (target - muzzle_pos).normalized()
	var acc_scale := maxf(Global.get_difficulty_enemy_accuracy_scale(), 0.25)
	var amount := 0.0 if shooting_convoy else tracer_damage
	if variant == "shotgun":
		_fire_buckshot(muzzle_pos, dir, acc_scale, amount)
	else:
		var spread := (0.012 + _distance * 0.00045) / acc_scale
		if variant == "sniper":
			spread = (0.004 + _distance * 0.000045) / acc_scale
		dir = (dir + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
				randf_range(-1.0, 1.0)) * spread).normalized()
		TracerScript.fire_enemy(get_parent(), muzzle_pos, dir, 55.0 if _demo_visual else tracer_speed,
				amount, self, _small_arm())
	if shooting_convoy:
		var world := get_world_3d()
		if world != null:
			var space := world.direct_space_state
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(muzzle_pos, target)
				q.collision_mask = 1
				q.exclude = [get_rid()]
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and hit.get("collider") == _convoy_target \
						and _convoy_target.has_method("take_damage"):
					_convoy_target.call("take_damage", tracer_damage * 0.40, hit.get("position"))
	CombatSfxScript.play_small_arm(get_parent(), muzzle_pos, variant)
	_muzzle_flash_dir(muzzle_pos, dir)
	_recoil = 0.20 if variant in ["sniper", "shotgun"] else 0.115


func _apply_recoil(delta: float) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	var target_z := _recoil
	_model.position.z = lerpf(_model.position.z, target_z, clampf(delta * 20.0, 0.0, 1.0))
	_recoil = move_toward(_recoil, 0.0, delta * 1.4)


func _muzzle_flash_dir(pos: Vector3, dir: Vector3) -> void:
	var scale_m := 1.45 if variant == "heavy" else (1.7 if variant in ["sniper", "shotgun"] else 1.10)
	if _demo_visual:
		scale_m *= 1.35
	var col := Color(1.0, 0.56, 0.18) if variant == "heavy" else Color(1.0, 0.82, 0.34)
	WeaponFxScript.spawn_world_muzzle_flash(get_parent(), pos, dir, scale_m, col, true, 0.16 if _demo_visual else 0.09)


func _muzzle_flash(position: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or _muzzle == null:
		return
	_ensure_muzzle_resources()
	var demo := _demo_visual
	var flash := MeshInstance3D.new()
	flash.mesh = _muzzle_outer_mesh_demo if demo else _muzzle_outer_mesh
	# Only the fading outer material needs a per-shot clone; geometry and the
	# steady inner star are shared class-wide.
	var material := _muzzle_outer_mat.duplicate() as StandardMaterial3D
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.position = Vector3.ZERO
	_muzzle.add_child(flash)
	# Hot white inner star so gunfire pops against grass/sky from FPV altitude.
	var core := MeshInstance3D.new()
	core.mesh = _muzzle_core_mesh_demo if demo else _muzzle_core_mesh
	core.material_override = _muzzle_core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.add_child(core)
	var life := 0.28 if _demo_visual else 0.12
	var tween := flash.create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * 3.25, life)
	tween.tween_property(material, "albedo_color", Color(1.0, 0.42, 0.05, 0.0), life)
	tween.chain().tween_callback(flash.queue_free)


func take_damage(amount: float, hit_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or not is_finite(amount):
		return
	if is_destroyed or not is_inside_tree() or not is_instance_valid(self):
		return
	var parent := get_parent()
	var valid_parent := parent != null and is_instance_valid(parent) and parent.is_inside_tree()
	health = maxf(0.0, health - amount)
	if _visuals:
		_flinch = 1.0
	if not _visuals and hit_position != Vector3.ZERO and health > 0.0 and valid_parent:
		ExplosionScript.spark_burst(parent, hit_position)
	var now := Time.get_ticks_msec()
	if now - _last_hit_fx_ms > 110:
		_last_hit_fx_ms = now
		var fx_pos := hit_position if hit_position != Vector3.ZERO \
				else global_position + Vector3.UP * 1.15
		if valid_parent:
			if _visuals:
				FieldEffect.spawn(parent, fx_pos, FieldEffect.Mode.HIT, 0.5)
			else:
				DestructionFxScript.hit(parent, self, fx_pos, "infantry", 1.0)
			CombatSfxScript.play_infantry_hit(parent, fx_pos, -4.0)
			if health > 0.0:
				CombatSfxScript.play_hitmarker(parent, false, -2.5)
	_suppress_timer = 2.6
	if _detailed_rig != null and is_instance_valid(_detailed_rig):
		_detailed_rig.hit_react(amount >= 10.0)
	_flash()
	_alert_group(global_position)
	if health <= 0.0:
		_destroy()


## Squad reaction: nearby infantry notice a hit, blast, or destroyed comrade.
## They duck briefly (suppression) and about a third scatter away from impact.
func _alert_group(source_pos: Vector3) -> void:
	if is_destroyed:
		return
	for node in _cached_group("enemy_infantry"):
		if node == self or node == null or not is_instance_valid(node) \
				or not node is EnemyRifleman:
			continue
		if (node as EnemyRifleman).global_position.distance_to(source_pos) < 42.0:
			(node as EnemyRifleman).call("_react_to_alert", source_pos)


func notify_blast(source_pos: Vector3, blast_radius: float) -> void:
	if is_destroyed or _disabled:
		return
	if global_position.distance_to(source_pos) <= blast_radius:
		_react_to_alert(source_pos)


func _react_to_alert(source_pos: Vector3) -> void:
	if is_destroyed or _disabled:
		return
	_suppress_timer = maxf(_suppress_timer, 2.0)
	if global_position.distance_to(source_pos) <= 110.0:
		_try_callout()
	var blast_d := global_position.distance_to(source_pos)
	if blast_d <= 26.0 and _dive_cooldown <= 0.0 and randf() < 0.45:
		# Hit the dirt immediately from nearby explosion or comrade going down!
		_panic_state = 0
		_panic_timer = 0.0
		_has_cover_target = false
		_dive_prone_timer = randf_range(1.8, 3.2)
		_dive_cooldown = randf_range(5.5, 9.0)
		_burst_left = 0
	elif _panic_state == 0 and _dive_prone_timer <= 0.0 and randf() < 0.55:
		var away := global_position - source_pos
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = Vector3.FORWARD
		var raw_dir := away.normalized().rotated(Vector3.UP, randf_range(-0.65, 0.65))
		var escape := _find_escape_direction(raw_dir, 0.35)
		if escape != Vector3.ZERO:
			_begin_panic_sprint(escape, randf_range(1.3, 2.4))
		else:
			_tactical_knee = true
	else:
		_tactical_knee = true
	# One-hop squad suppression: a soldier who ducks can pass the alarm to a
	# nearby mate, so a hit ripples through a tight squad without cascading
	# across the whole map.
	if not _alert_forwarded and randf() < 0.45:
		_alert_forwarded = true
		_alert_group(source_pos)


func _flash() -> void:
	if _meshes.is_empty():
		return
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.albedo_color = Color(1.0, 0.72, 0.28, 0.65)
	_flash_token += 1
	var token := _flash_token
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = _flash_material
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	await tree.create_timer(0.07).timeout
	if not is_inside_tree() or not is_instance_valid(self) or is_destroyed or token != _flash_token:
		return
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = null


func _emit_ew_rifle_beam() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var reb := tree.get_first_node_in_group("reb_system")
	if reb == null or not reb.has_method("register_dynamic_jammer"):
		return
	if _ew_gun_jammer_id.is_empty():
		_ew_gun_jammer_id = "ew_rifle_%d" % get_instance_id()
	var yaw := rotation.y + PI
	if _drone != null and is_instance_valid(_drone):
		var to_d := _drone.global_position - global_position
		to_d.y = 0.0
		if to_d.length_squared() > 0.01:
			yaw = atan2(to_d.x, to_d.z)
	reb.call("register_dynamic_jammer", _ew_gun_jammer_id, self, detect_range + 15.0, 0.74, true, yaw, 34.0)
	_ew_gun_active = true


func _clear_ew_rifle_beam() -> void:
	if not _ew_gun_active and _ew_gun_jammer_id.is_empty():
		return
	_ew_gun_active = false
	var tree := get_tree()
	if tree != null and not _ew_gun_jammer_id.is_empty():
		var reb := tree.get_first_node_in_group("reb_system")
		if reb != null and reb.has_method("unregister_dynamic_jammer"):
			reb.call("unregister_dynamic_jammer", _ew_gun_jammer_id)


func _destroy() -> void:
	if is_destroyed:
		return
	_clear_ew_rifle_beam()
	_alert_group(global_position)
	is_destroyed = true
	# The ragdoll death pose lives on the rig child and keeps animating; this
	# body has no AI or visuals left to drive, so stop its callbacks for good.
	set_physics_process(false)
	set_process(false)
	remove_from_group("combat_target")
	remove_from_group("primary_combat_target")
	remove_from_group("bonus_combat_target")
	collision_layer = 0
	collision_mask = 0
	_burst_left = 0
	if _label != null and is_instance_valid(_label):
		_label.visible = false
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	var parent := get_parent()
	if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
		if not _visuals:
			ExplosionScript.spark_burst(parent, global_position + Vector3.UP * 1.1)
			ExplosionScript.smoke_column(parent, global_position + Vector3.UP * 0.3, 8.0)
		CombatSfxScript.play_soldier_death(parent,
				global_position + Vector3.UP * 1.0, -3.5)
	if Fragments.scatter(self, _model):
		if is_instance_valid(_lod_proxy):
			_lod_proxy.hide()
		if is_instance_valid(_shadow):
			_shadow.hide()
	elif _visuals:
		_fall_on_surface()
	elif _detailed_rig != null and is_instance_valid(_detailed_rig):
		if _lod_proxy != null and is_instance_valid(_lod_proxy):
			_lod_proxy.visible = false
		_using_proxy = false
		if _model != null and is_instance_valid(_model):
			_model.visible = true
		if _shadow != null and is_instance_valid(_shadow):
			_shadow.visible = true
		_detailed_rig.set_mobile_animation_lod(0.0)
		_detailed_rig.set_process(true)
		_detailed_rig.play_death()
	else:
		if _lod_proxy != null and is_instance_valid(_lod_proxy):
			_lod_proxy.visible = false
		_using_proxy = false
		if _model != null and is_instance_valid(_model):
			_model.visible = true
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(self, "rotation:x", deg_to_rad(82.0), 0.42)
		tween.tween_property(self, "position:y", position.y - 0.12, 0.42)
	destroyed.emit(points)


func _fall_on_surface() -> void:
	# Restore the real skeleton even if the last LOD tick had paused it.
	if _lod_proxy:
		_lod_proxy.hide()
	_using_proxy = false
	_model.show()
	if _shadow != null and is_instance_valid(_shadow):
		_shadow.show()
	var ray := FieldVisuals.sweep(self)
	var up := Vector3.UP
	var ground := global_position
	if FieldVisuals.contact(ray, ground + Vector3.UP * 1.25, Vector3.DOWN * 5.0, 0.0):
		if ray.get_collision_normal().y > 0.55:
			up = ray.get_collision_normal()
			ground = ray.get_collision_point()
	ray.queue_free()
	var facing := (-global_basis.z).slide(up).normalized()
	var aligned := Basis.looking_at(facing, up).scaled(scale)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "global_transform", Transform3D(aligned, ground), 0.32)
	tween.tween_property(_shadow, "scale", Vector3(1.2, 1, 2.1), 0.48)
	if _detailed_rig and _detailed_rig.has_collapse():
		tween.tween_property(_model, "rotation", Vector3.ZERO, 0.18)
		tween.tween_property(_model, "position:y", 0.0, 0.18)
		_detailed_rig.set_mobile_animation_lod(0.0)
		_detailed_rig.set_process(true)
		_detailed_rig.play_death()
	else:
		if _detailed_rig:
			_detailed_rig.set_process(false)
		tween.tween_property(_model, "rotation:x", -PI * 0.5, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(_model, "position", Vector3(0, 0.14, -0.32), 0.58)
		tween.chain().tween_property(_model, "position:y", 0.105, 0.14)


## QA-only: force a burst (slightly off-target) for the screenshot preview.
func demo_warm_up() -> void:
	if is_destroyed or _disabled:
		return
	_demo_miss = true
	_demo_visual = true
	_recover = 0.0
	_burst_left = burst_shots
	_shot_cd = 0.0


func _qa_disabled() -> bool:
	if OS.has_environment("DRONE_INFANTRY_DEMO") or OS.has_environment("DRONE_AUTOTEST_INFANTRY") or OS.has_environment("DRONE_WALK_DEMO"):
		return false
	var qa := OS.has_environment("DRONE_AUTOTEST") or \
			OS.has_environment("DRONE_AUTOTEST_COMBAT") or \
			OS.has_environment("DRONE_SCREENSHOT") or \
			OS.has_environment("DRONE_SHOWCASE") or \
			OS.has_environment("DRONE_COMBAT_DEMO") or \
			OS.has_environment("DRONE_AA_DEMO") or \
			OS.has_environment("DRONE_RESULTS_DEMO") or \
			OS.has_environment("DRONE_CLEAR_RANGE")
	return qa
