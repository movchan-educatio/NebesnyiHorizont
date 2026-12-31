## Tactical Operations 2.0 — Battlefield C2 Director.
##
## Coordinates dynamic enemy battlefield behavior across radar units, AA nests,
## armored vehicles, infantry squads, smoke screens, and BDA telemetry:
##   1. Radar -> AA / Infantry target handoff (shared cueing track with TTL).
##   2. Vehicle aerosol smoke-screen deployment (blocks RGB/optical LOS,
##      transparent to Physical FLIR thermal pass).
##   3. Centralized BDA event bus for HUD alerts, Contracts & Career medals.
class_name BattlefieldDirector
extends Node

signal radar_track_updated(track: Dictionary)
signal radar_link_severed(source_name: String)
signal smoke_screen_deployed(world_pos: Vector3, radius: float)
signal bda_reported(unit: Node, bda: Dictionary)

const TRACK_TTL_SEC := 6.5
const MAX_ACTIVE_SMOKE_CLOUDS := 14
const DestructionFxScript := preload("res://combat/destruction_fx.gd")

## Active shared radar track: {pos, vel, confidence, source_id, source_name, expires_at_sec, range_bonus}
var _shared_track: Dictionary = {}
## Active smoke volumes: [{pos, radius, expires_at_sec, thermal_opaque, node}]
var _smoke_volumes: Array[Dictionary] = []
var _bda_history: Array[Dictionary] = []
var _clock_sec: float = 0.0
var _flir_active: bool = false

static var _smoke_process_mat: ParticleProcessMaterial = null


static func clear_static_caches() -> void:
	_smoke_process_mat = null


static func find_in_tree(from: Node) -> BattlefieldDirector:
	if from == null or not is_instance_valid(from):
		return null
	var tree := from.get_tree()
	if tree == null:
		return null
	var found := tree.get_first_node_in_group("battlefield_director")
	return found as BattlefieldDirector


func _ready() -> void:
	add_to_group("battlefield_director")
	set_physics_process(true)


func _exit_tree() -> void:
	clear_smoke_screens()


func _physics_process(delta: float) -> void:
	_clock_sec += delta
	# Expire stale radar track if source died or TTL elapsed
	if not _shared_track.is_empty():
		var expired := _clock_sec >= float(_shared_track.get("expires_at_sec", 0.0))
		var src_id: int = int(_shared_track.get("source_id", 0))
		var src_dead := false
		if src_id != 0:
			var src_obj := instance_from_id(src_id)
			if not is_instance_valid(src_obj):
				src_dead = true
			elif src_obj is Node and ((src_obj as Node).is_queued_for_deletion() or (src_obj as Node).get("is_destroyed") == true):
				src_dead = true
		if expired or src_dead:
			var prev_name := str(_shared_track.get("source_name", "RADAR"))
			_shared_track.clear()
			if src_dead:
				radar_link_severed.emit(prev_name)

	# Animate and expire smoke screens
	if not _smoke_volumes.is_empty():
		for i in range(_smoke_volumes.size() - 1, -1, -1):
			var vol: Dictionary = _smoke_volumes[i]
			var exp_t := float(vol.get("expires_at_sec", 0.0))
			var dur := maxf(float(vol.get("duration", 14.0)), 1.0)
			var left := exp_t - _clock_sec
			var node: Node3D = vol.get("node", null) as Node3D
			if left <= 0.0:
				if node != null and is_instance_valid(node):
					node.queue_free()
				_smoke_volumes.remove_at(i)
			elif node != null and is_instance_valid(node):
				var alpha_base := clampf(left / 2.6, 0.0, 1.0) * 0.84
				var eff_alpha := alpha_base * (0.08 if _flir_active else 1.0)
				_set_smoke_node_alpha(node, eff_alpha)
				if left <= 3.0:
					for c in node.get_children():
						if c is GPUParticles3D:
							(c as GPUParticles3D).emitting = false


# ------------------------------------------------------------ Radar Handoff

## Called by radar-equipped units (SAM, SPAAG, Recon UAV, forward observers)
## when they acquire the player drone. Broadcasts a live firing cue to allied AA/infantry.
func report_radar_detection(source: Node3D, target_pos: Vector3,
		target_vel: Vector3 = Vector3.ZERO, confidence: float = 1.0) -> void:
	if source == null or not is_instance_valid(source):
		return
	if source.get("is_destroyed") == true:
		return
	# Optics/radar damaged units lose their data-link broadcast capability
	var ah: Variant = source.get("_armor_hitbox")
	if ah != null and ah.get("optics_destroyed") == true:
		return
	var track := {
		"pos": target_pos,
		"vel": target_vel,
		"confidence": clampf(confidence, 0.1, 1.0),
		"source_id": source.get_instance_id(),
		"source_name": str(source.name),
		"source_pos": source.global_position,
		"expires_at_sec": _clock_sec + TRACK_TTL_SEC,
		"updated_at_sec": _clock_sec,
	}
	_shared_track = track
	radar_track_updated.emit(track)


func has_active_radar_track() -> bool:
	return not _shared_track.is_empty() and _clock_sec < float(_shared_track.get("expires_at_sec", 0.0))


## Queried by AA guns, armored vehicles, and infantry to receive radar-cued bearing & range boost.
func query_shared_target(observer_pos: Vector3, max_relay_dist: float = 340.0) -> Dictionary:
	if not has_active_radar_track():
		return {}
	var src_pos: Vector3 = _shared_track.get("source_pos", Vector3.ZERO)
	if observer_pos.distance_to(src_pos) > max_relay_dist:
		return {}
	var dt := maxf(_clock_sec - float(_shared_track.get("updated_at_sec", _clock_sec)), 0.0)
	var predicted_pos: Vector3 = (_shared_track["pos"] as Vector3) + (_shared_track["vel"] as Vector3) * minf(dt, 1.5)
	return {
		"pos": predicted_pos,
		"vel": _shared_track["vel"],
		"confidence": float(_shared_track["confidence"]),
		"source_name": str(_shared_track["source_name"]),
		"range_mult": 1.22,
		"reaction_mult": 1.35,
	}


# ------------------------------------------------------------ Smoke Screens

## Deploys an aerosol smoke screen around a vehicle (blocks optical/AI LOS,
## while remaining 92% transparent to Physical FLIR thermal sensors).
func deploy_smoke_screen(parent_3d: Node3D, origin: Vector3, forward_dir: Vector3 = Vector3.FORWARD,
		radius: float = 11.5, duration: float = 14.0) -> Node3D:
	if _smoke_volumes.size() >= MAX_ACTIVE_SMOKE_CLOUDS:
		var oldest: Dictionary = _smoke_volumes.pop_front() as Dictionary
		var old_node: Node3D = oldest.get("node", null) as Node3D
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()

	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z)
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var center := origin + fwd * 3.5 + Vector3.UP * 2.2

	var smoke_root: Node3D = null
	if parent_3d != null and is_instance_valid(parent_3d) and parent_3d.is_inside_tree():
		smoke_root = _build_smoke_cluster(center, radius)
		parent_3d.add_child(smoke_root)
		if _flir_active:
			_set_smoke_node_alpha(smoke_root, 0.07)

	var vol := {
		"pos": center,
		"radius": radius,
		"duration": duration,
		"expires_at_sec": _clock_sec + duration,
		"thermal_opaque": false,
		"node": smoke_root,
	}
	_smoke_volumes.append(vol)
	smoke_screen_deployed.emit(center, radius)
	return smoke_root


func _build_smoke_cluster(center: Vector3, radius: float) -> Node3D:
	if _smoke_process_mat == null:
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 2.6
		pm.direction = Vector3(0.18, 1.0, 0.12)
		pm.spread = 48.0
		pm.gravity = Vector3(0.45, 0.65, -0.22)
		pm.initial_velocity_min = 1.4
		pm.initial_velocity_max = 3.2
		pm.damping_min = 0.55
		pm.damping_max = 1.15
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_min = -32.0
		pm.angular_velocity_max = 32.0
		var scale_curve := Curve.new()
		scale_curve.max_value = 1.75
		scale_curve.add_point(Vector2(0.0, 0.42))
		scale_curve.add_point(Vector2(0.28, 1.10))
		scale_curve.add_point(Vector2(1.0, 1.75))
		var scale_tex := CurveTexture.new()
		scale_tex.curve = scale_curve
		pm.scale_curve = scale_tex
		var grad := Gradient.new()
		grad.colors = PackedColorArray([
			Color(0.84, 0.85, 0.82, 0.0),
			Color(0.76, 0.78, 0.74, 0.92),
			Color(0.68, 0.70, 0.67, 0.72),
			Color(0.60, 0.62, 0.60, 0.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.16, 0.68, 1.0])
		var grad_tex := GradientTexture1D.new()
		grad_tex.gradient = grad
		pm.color_ramp = grad_tex
		_smoke_process_mat = pm

	var root := Node3D.new()
	root.name = "TacticalSmokeScreen"
	root.add_to_group("smoke_screen")
	root.position = center

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.82, 0.84, 0.80, 0.84)
	mat.albedo_texture = DestructionFxScript.create_cloud_puff_texture()
	root.set_meta("smoke_material", mat)

	var quad := QuadMesh.new()
	var puff_size := clampf(radius * 0.78, 6.5, 11.5)
	quad.size = Vector2(puff_size, puff_size)
	quad.material = mat

	var offsets := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(radius * 0.38, -0.2, radius * 0.18),
		Vector3(-radius * 0.38, -0.2, -radius * 0.18),
	]
	var low_q := QualityManager.get_active_level() == QualityManager.Level.LOW
	for i in range(offsets.size()):
		var gp := GPUParticles3D.new()
		gp.name = "SmokeGrenadePlume_%d" % i
		gp.position = offsets[i] as Vector3
		gp.amount = 10 if low_q else 18
		gp.lifetime = 4.2
		gp.preprocess = 0.65
		gp.local_coords = false
		gp.fixed_fps = 30
		gp.randomness = 0.28
		var extent := maxf(radius, puff_size + 12.0)
		gp.visibility_aabb = AABB(Vector3(-extent, -10.0, -extent), Vector3(extent * 2.0, 44.0, extent * 2.0))
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.process_material = _smoke_process_mat
		gp.draw_pass_1 = quad
		gp.emitting = DisplayServer.get_name() != "headless"
		root.add_child(gp)
	return root


func _set_smoke_node_alpha(node: Node3D, alpha: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var mat: Variant = node.get_meta("smoke_material", null)
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		sm.albedo_color.a = clampf(alpha, 0.0, 0.92)


## Called by ThermalVisionSystem when FLIR toggles ON/OFF so conventional smoke
## becomes IR-transmissive in thermal optics!
func set_flir_active(active: bool) -> void:
	if _flir_active == active:
		return
	_flir_active = active
	for vol in _smoke_volumes:
		var node: Node3D = vol.get("node", null) as Node3D
		if node != null and is_instance_valid(node):
			_set_smoke_node_alpha(node, 0.07 if active else 0.86)


func is_flir_active() -> bool:
	return _flir_active


## Returns true if optical segment `from -> to` passes through an active smoke cloud.
## If `using_flir` is true, conventional smoke does NOT obscure thermal LOS!
func is_los_obscured_by_smoke(from: Vector3, to: Vector3, using_flir: bool = false) -> bool:
	if _smoke_volumes.is_empty():
		return false
	var seg := to - from
	var seg_len_sq := seg.length_squared()
	if seg_len_sq < 0.001:
		return false
	for vol in _smoke_volumes:
		if using_flir and not bool(vol.get("thermal_opaque", false)):
			continue
		var center: Vector3 = vol["pos"] as Vector3
		var rad := float(vol["radius"])
		var t := clampf((center - from).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := from + seg * t
		if closest.distance_squared_to(center) <= rad * rad:
			return true
	return false


func active_smoke_count() -> int:
	return _smoke_volumes.size()


func clear_smoke_screens() -> void:
	for vol in _smoke_volumes:
		var node: Node3D = vol.get("node", null) as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_smoke_volumes.clear()


# ------------------------------------------------------------ BDA Reporting

func report_bda(unit: Node, bda: Dictionary) -> void:
	if bda.is_empty():
		return
	var entry := bda.duplicate(true)
	entry["unit_name"] = str(unit.name) if (unit != null and is_instance_valid(unit)) else ""
	entry["time_sec"] = _clock_sec
	_bda_history.append(entry)
	if _bda_history.size() > 64:
		_bda_history.pop_front()
	bda_reported.emit(unit, entry)


func get_bda_history() -> Array[Dictionary]:
	return _bda_history
