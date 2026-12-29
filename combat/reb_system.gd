## Radio-physics and electronic-warfare model for the FPV link.
##
## Computes a line-of-sight link between the pilot antenna and the drone:
##   * distance / radio-horizon loss;
##   * terrain and tree-line occlusion (raycast, so a dive into a ravine or
##     behind a hill really does break the picture);
##   * enemy EW domes (150-250 m) and directional jammers;
##   * latency, stick jitter, packet loss, video tearing and failsafe.
##
## The FPV overlay and the radio controller read the public fields every
## frame, so the picture and the controls degrade together.
class_name RebSystem
extends Node3D

signal link_updated(lq: float)
signal failsafe_changed(active: bool)
signal frequency_hopped(band_name: String, shield_sec: float)
signal relay_state_changed(active: bool)

const FHSS_BANDS: Array[String] = [
	"915 MHz ELRS",
	"868 MHz LORA",
	"2.4 GHz FHSS",
	"1.3 GHz VRX",
	"5.8 GHz RACE",
]
const FHSS_BOOST_DURATION := 10.0
const FHSS_COOLDOWN_SEC := 15.0
const FHSS_JAM_REDUCTION := 0.65
const JAMMER_MAST: PackedScene = preload("res://Assets/combat/ew_jammer_mast.glb")

## Pilot/home antenna position.  Set by the level after spawning.
@export var home_position := Vector3.ZERO
@export var use_own_position_as_home := true
@export var antenna_height := 1.8
## Range at which the link reaches zero in free space (calibrated to the 384 m frontline arena).
@export var base_range_m := 680.0
## Extra loss when terrain blocks the direct ray.
@export var occlusion_loss := 0.72
## Global multiplier for EW effects.  The domes stay visible and dangerous, forcing
## altitude/routing adaptation without instantly downing the aircraft on a graze.
@export var ew_effect_scale := 0.78
## Smoothing so the picture does not flicker between two states.
@export var smoothing := 4.0
## Seconds below the failsafe threshold before the receiver cuts.
@export var failsafe_delay := 1.2
@export var failsafe_lq := 0.10

@export var ew_domes: Array = []

var link_quality := 1.0
var signal_strength := 1.0
var bitrate_mbps := 50.0
var packet_loss := 0.0
var latency_spike := 0.0
var tear_amount := 0.0
var interference := 0.0
var latency_ms := 18.0
var stick_jitter := Vector2.ZERO
var failsafe := false
var distance_m := 0.0
var blocked := false
var in_ew := 0.0
## EW 2.0: Dynamic mobile jammers (EW trucks, anti-drone rifles), Friendly Relay UAV & FHSS.
var _dynamic_jammers: Dictionary = {}
var mobile_ew_active := false
var active_jammer_count := 0
var relay_active := false
var relay_node: Node3D = null
var relay_distance_m := 0.0
var _cached_relay_los := false
var fhss_band_index := 0
var fhss_band_name := "915 MHz ELRS"
var fhss_boost_timer := 0.0
var fhss_cooldown := 0.0
var fhss_shield := 0.0
var fhss_hop_count := 0
## False when the player disabled link limits in "Other settings".  The REB
## node then keeps reporting a perfect link so the drone can fly out of range.
var limits_enabled := true
## Independent gate for the EW domes.  Range/terrain loss can stay active
## while electronic warfare is switched off (training progression).
var reb_zones_enabled := true
## Always keep telemetry/video clean and mast domes disabled in Freestyle.
var unlimited_freestyle := false
## Fiber-optic tether state (EW & radio-horizon immune until cable breaks/runs out).
const FIBER_SPOOL_LIMIT_M := 2500.0
var fiber_optic_active := false
var fiber_snapped := false
var fiber_remaining_m := FIBER_SPOOL_LIMIT_M
var fiber_deployed_m := 0.0
var fiber_tension := 0.0
var fiber_snag_count := 0
var _fiber_prev_pos := Vector3.ZERO
var _fiber_has_prev := false
var _fiber_anchor_pos := Vector3.ZERO
var _fiber_snag_timer := 0.0

var _drone: Node3D = null
var _radio: Node = null
var _below_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _masts: Array[Node3D] = []
var _los_timer := 0.0
var _cached_los := true
var _global_node: Node = null
var _unlimited_applied := false
var _los_query: PhysicsRayQueryParameters3D = null
var _los_result := PhysicsIntersectRayResult3D.new()
var _los_exclude_rid: RID = RID()


func _ready() -> void:
	add_to_group("reb_system")
	_rng.randomize()
	limits_enabled = _read_limits_enabled()
	reb_zones_enabled = _read_reb_zones_enabled()
	if use_own_position_as_home:
		home_position = global_position
	_drone = get_tree().get_first_node_in_group("player_drone")
	if _drone == null and get_tree().current_scene != null:
		_drone = get_tree().current_scene.get_node_or_null("Drone") as Node3D
	_radio = get_tree().current_scene.get_node_or_null("RadioController") if get_tree().current_scene != null else null
	if _radio != null:
		_radio.set("link_provider", self)
	_build_masts()


func _build_masts() -> void:
	for dome in ew_domes:
		_build_mast(dome.get("position", Vector3.ZERO),
				bool(dome.get("directional", false)), float(dome.get("yaw", 0.0)))


func add_ew_dome(pos: Vector3, radius: float = 200.0, strength: float = 0.85,
		directional: bool = false, yaw_rad: float = 0.0, fov_deg: float = 70.0) -> void:
	ew_domes.append({
		"position": pos,
		"radius": clampf(radius, 20.0, 600.0),
		"strength": clampf(strength, 0.0, 1.0),
		"directional": directional,
		"yaw": yaw_rad,
		"fov": deg_to_rad(clampf(fov_deg, 10.0, 360.0)),
	})
	_build_mast(pos, directional, yaw_rad)


## EW 2.0: Register or update a live mobile jammer (EW Truck or Anti-Drone EW Rifle).
## Automatically tracks the node's current world position and clears when destroyed/freed.
func register_dynamic_jammer(jammer_id: String, emitter: Node3D, radius: float = 195.0,
		strength: float = 0.88, directional: bool = false,
		yaw_rad: float = 0.0, fov_deg: float = 65.0) -> void:
	if jammer_id.is_empty() or emitter == null or not is_instance_valid(emitter):
		return
	_dynamic_jammers[jammer_id] = {
		"node": emitter,
		"radius": clampf(radius, 18.0, 500.0),
		"strength": clampf(strength, 0.0, 1.0),
		"directional": directional,
		"yaw": yaw_rad,
		"fov": deg_to_rad(clampf(fov_deg, 10.0, 360.0)),
	}


func unregister_dynamic_jammer(jammer_id: String) -> void:
	if _dynamic_jammers.has(jammer_id):
		_dynamic_jammers.erase(jammer_id)


func get_dynamic_jammer_count() -> int:
	return _dynamic_jammers.size()


## EW 2.0: Frequency Hopping (FHSS) — jump to a clean radio channel to cut
## hostile EW jamming effectiveness by 65% until enemy jammers re-lock.
func trigger_frequency_hop() -> Dictionary:
	if fhss_cooldown > 0.0:
		return {
			"ok": false,
			"band": fhss_band_name,
			"cooldown": fhss_cooldown,
		}
	fhss_band_index = (fhss_band_index + 1) % FHSS_BANDS.size()
	fhss_band_name = FHSS_BANDS[fhss_band_index]
	fhss_boost_timer = FHSS_BOOST_DURATION
	fhss_cooldown = FHSS_COOLDOWN_SEC
	fhss_shield = FHSS_JAM_REDUCTION
	fhss_hop_count += 1
	frequency_hopped.emit(fhss_band_name, fhss_boost_timer)
	return {
		"ok": true,
		"band": fhss_band_name,
		"shield_sec": fhss_boost_timer,
		"cooldown": fhss_cooldown,
	}


func get_telemetry_summary() -> Dictionary:
	return {
		"lq": link_quality,
		"in_ew": in_ew,
		"blocked": blocked,
		"failsafe": failsafe,
		"relay_active": relay_active,
		"fhss_band": fhss_band_name,
		"fhss_shield": fhss_shield,
		"fhss_boost_left": fhss_boost_timer,
		"fhss_cooldown": fhss_cooldown,
		"mobile_ew_active": mobile_ew_active,
		"active_jammers": active_jammer_count,
		"fiber_active": fiber_optic_active,
		"fiber_remaining_m": fiber_remaining_m,
	}


## A visible antenna mast at each jammer so the player can learn to avoid it.
func _build_mast(pos: Vector3, directional: bool, yaw_rad: float) -> void:
	var root := JAMMER_MAST.instantiate() as Node3D
	root.position = pos
	# Dome yaw starts at +Z, while the panel faces local -Z.
	if directional:
		root.rotation.y = yaw_rad + PI
	root.visible = limits_enabled and reb_zones_enabled
	add_child(root)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.12, 0.08)
	lamp.light_energy = 1.4
	lamp.omni_range = 5.0
	lamp.position.y = 6.6
	root.add_child(lamp)
	_masts.append(root)


func _physics_process(delta: float) -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	if _drone == null or not is_instance_valid(_drone):
		_drone = tree.get_first_node_in_group("player_drone")
		if _drone == null and tree.current_scene != null:
			_drone = tree.current_scene.get_node_or_null("Drone") as Node3D
		if _drone == null or not is_instance_valid(_drone):
			return
	var drone_pos := _drone.global_position
	distance_m = drone_pos.distance_to(home_position)

	if unlimited_freestyle:
		if limits_enabled or reb_zones_enabled:
			limits_enabled = false
			reb_zones_enabled = false
			_set_masts_visible(false)
		if not _unlimited_applied or in_ew > 0.0:
			_apply_unlimited_link()
		return
	# Simulator aid: "link_limit" off means no range, terrain, static EW or failsafe
	# effects.  Reading the setting live lets the pause menu toggle it in flight.
	var limits := _read_limits_enabled()
	var zones := _read_reb_zones_enabled()
	if limits != limits_enabled or zones != reb_zones_enabled:
		limits_enabled = limits
		reb_zones_enabled = zones
		_set_masts_visible(limits_enabled and reb_zones_enabled)
		_unlimited_applied = false
	# Tick FHSS timers
	if fhss_boost_timer > 0.0:
		fhss_boost_timer = maxf(fhss_boost_timer - delta, 0.0)
		fhss_shield = FHSS_JAM_REDUCTION * clampf(fhss_boost_timer / 2.0, 0.25, 1.0) if fhss_boost_timer > 0.0 else 0.0
	else:
		fhss_shield = 0.0
	if fhss_cooldown > 0.0:
		fhss_cooldown = maxf(fhss_cooldown - delta, 0.0)

	var fiber_enabled := is_fiber_optic_enabled()
	# Unlimited range protects controls and failsafe. Nearby combat units can
	# still disturb the video feed, independently of the optional static domes.
	if not limits_enabled and not fiber_enabled:
		fiber_optic_active = false
		if not _unlimited_applied:
			_apply_unlimited_link()
		if Global.play_mode == Global.PlayMode.COMBAT or Global.combat_training:
			in_ew = _mobile_interference(drone_pos) * (1.0 - fhss_shield) * ew_effect_scale
			interference = in_ew * 0.72
			tear_amount = in_ew * 0.4
		return
	if fiber_enabled:
		if not fiber_optic_active:
			_unlimited_applied = false
		if fiber_snapped:
			mobile_ew_active = false
			active_jammer_count = 0
			fiber_optic_active = false
			_unlimited_applied = false
			link_quality = 0.0
			signal_strength = 0.0
			bitrate_mbps = 1.0
			packet_loss = 1.0
			latency_spike = 1.0
			tear_amount = 1.0
			interference = 1.0
			latency_ms = 380.0
			in_ew = 0.0
			blocked = true
			stick_jitter = Vector2(
					_rng.randf_range(-0.35, 0.35),
					_rng.randf_range(-0.35, 0.35))
			if not failsafe:
				failsafe = true
				failsafe_changed.emit(true)
			if _radio != null and is_instance_valid(_radio):
				_radio.set("input_latency_frames", 28)
			emit_signal("link_updated", 0.0)
			return
		fiber_optic_active = true
		_update_fiber_tether_physics(delta, drone_pos)
		if fiber_snapped:
			return
		if not _unlimited_applied:
			_apply_unlimited_link()
		return
	fiber_optic_active = false
	_unlimited_applied = false

	# 1. Free-space distance loss (respects Workshop Pro VTX link upgrades).
	var eff_range := base_range_m
	if _drone != null and is_instance_valid(_drone) and _drone.get("engineering_vtx_range_m") != null:
		var custom_r := float(_drone.get("engineering_vtx_range_m"))
		if custom_r > 100.0:
			eff_range = custom_r

	# 2. Terrain / tree-line occlusion & Friendly Relay UAV dual-path LOS.
	var home_ant := home_position + Vector3.UP * antenna_height
	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.10
		_cached_los = _line_of_sight(home_ant, drone_pos)
		_cached_relay_los = _evaluate_relay_los(home_ant, drone_pos)
	var prev_relay := relay_active
	relay_active = _cached_relay_los and (not _cached_los or distance_m > eff_range * 0.55)
	if relay_active != prev_relay:
		relay_state_changed.emit(relay_active)

	var los := _cached_los or relay_active
	var effective_dist := distance_m
	if relay_active:
		eff_range *= 1.45
		effective_dist = minf(distance_m, relay_distance_m * 0.85)
	var distance_lq := clampf(1.0 - effective_dist / maxf(eff_range, 1.0), 0.0, 1.0)

	var occlusion := 0.0
	if not los:
		occlusion = occlusion_loss * clampf(distance_m / 120.0, 0.25, 1.0)

	# 3. EW domes (static masts + EW 2.0 dynamic mobile EW trucks & anti-drone rifles).
	var ew := 0.0
	var live_jammers := 0
	if reb_zones_enabled:
		for dome in ew_domes:
			var dpos: Vector3 = dome.get("position", Vector3.ZERO)
			var radius: float = float(dome.get("radius", 200.0))
			var d := drone_pos.distance_to(dpos)
			if d > radius:
				continue
			live_jammers += 1
			var falloff := 1.0 - d / radius
			var s: float = float(dome.get("strength", 0.8)) * falloff
			if bool(dome.get("directional", false)):
				var to_drone := (drone_pos - dpos)
				to_drone.y = 0.0
				var fwd := Vector3(sin(float(dome.get("yaw", 0.0))), 0.0,
						cos(float(dome.get("yaw", 0.0))))
				if to_drone.length() > 0.01 and fwd.angle_to(to_drone.normalized()) > float(dome.get("fov", 1.2)) * 0.5:
					s *= 0.15
			ew = maxf(ew, s)

	ew = maxf(ew, _mobile_interference(drone_pos))
	active_jammer_count += live_jammers
	# Relay elevation angle + active FHSS frequency hop mitigate enemy jamming!
	if relay_active:
		ew *= 0.75
	if fhss_shield > 0.0:
		ew *= (1.0 - fhss_shield)
	ew = clampf(ew * ew_effect_scale, 0.0, 1.0)
	in_ew = ew

	var target_lq := clampf(distance_lq - occlusion - ew * 0.85, 0.0, 1.0)
	var blend := clampf(delta * smoothing, 0.0, 1.0)
	link_quality = lerpf(link_quality, target_lq, blend)
	blocked = not los
	signal_strength = clampf(link_quality * (1.0 - ew * 0.35)
			+ _rng.randf_range(-0.025, 0.025), 0.0, 1.0)

	# 4. Downlink quality: digital bitrate collapses, analog tears.
	bitrate_mbps = lerpf(1.0, 50.0, pow(link_quality, 1.35))
	packet_loss = clampf((1.0 - link_quality) * 1.15 + ew * 0.18, 0.0, 1.0)
	latency_spike = clampf((1.0 - link_quality) * 0.95 + ew * 0.45, 0.0, 1.0)
	tear_amount = clampf((1.0 - link_quality) * 1.25 + ew * 0.55, 0.0, 1.0)
	interference = clampf(ew * 1.25 + (1.0 - link_quality) * 0.35, 0.0, 1.0)
	latency_ms = 18.0 + (1.0 - link_quality) * 230.0 + ew * 130.0

	# 5. Stick jitter: the pilot's corrections get noisy before the link dies.
	var jitter_scale := (1.0 - link_quality) * 0.30 + ew * 0.12
	stick_jitter = Vector2(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0)) * jitter_scale

	# 6. Failsafe: hold for a moment below the threshold, then cut.
	if link_quality < failsafe_lq:
		_below_timer += delta
		if _below_timer >= failsafe_delay and not failsafe:
			failsafe = true
			failsafe_changed.emit(true)
	else:
		_below_timer = maxf(_below_timer - delta * 2.0, 0.0)
		if failsafe and link_quality > 0.28:
			failsafe = false
			failsafe_changed.emit(false)

	if _radio != null:
		var tick_ms := 1000.0 / float(maxi(Engine.physics_ticks_per_second, 30))
		_radio.set("input_latency_frames", int(clampf(latency_ms / tick_ms, 0.0, 28.0)))
	emit_signal("link_updated", link_quality)


func _mobile_interference(drone_pos: Vector3) -> float:
	var ew := 0.0
	mobile_ew_active = false
	active_jammer_count = 0
	if not _dynamic_jammers.is_empty():
		var dead_keys: Array[String] = []
		for jid in _dynamic_jammers.keys():
			var rec: Dictionary = _dynamic_jammers[jid] as Dictionary
			var emitter: Variant = rec.get("node", null)
			if not is_instance_valid(emitter) or not (emitter is Node3D) \
					or not (emitter as Node3D).is_inside_tree() \
					or (emitter as Node).get("is_destroyed") == true:
				dead_keys.append(str(jid))
				continue
			var epos := (emitter as Node3D).global_position
			var eradius := float(rec.get("radius", 195.0))
			var ed := drone_pos.distance_to(epos)
			if ed > eradius:
				continue
			active_jammer_count += 1
			var efall := 1.0 - ed / eradius
			var es := float(rec.get("strength", 0.88)) * efall
			if bool(rec.get("directional", false)):
				var to_d := drone_pos - epos
				to_d.y = 0.0
				var eyaw := float(rec.get("yaw", 0.0))
				var efwd := Vector3(sin(eyaw), 0.0, cos(eyaw))
				if to_d.length() > 0.01 and efwd.angle_to(to_d.normalized()) > float(rec.get("fov", 0.7)) * 0.5:
					es *= 0.12
			if es > 0.08:
				mobile_ew_active = true
			ew = maxf(ew, es)
		for dk in dead_keys:
			_dynamic_jammers.erase(dk)
	return ew


func _read_limits_enabled() -> bool:
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return true
	var config = settings.get("hud_config")
	if config is Dictionary:
		return bool((config as Dictionary).get("link_limit", true))
	return true


func _read_reb_zones_enabled() -> bool:
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return true
	var config = settings.get("hud_config")
	if config is Dictionary:
		return bool((config as Dictionary).get("reb_zones", true))
	return true


func is_fiber_optic_enabled() -> bool:
	if _drone != null and is_instance_valid(_drone):
		var ew_val: Variant = _drone.get("engineering_ew_immune")
		if ew_val is bool and bool(ew_val):
			return true
	var global_node := _global_node if _global_node != null else get_node_or_null("/root/Global")
	if global_node == null:
		return false
	_global_node = global_node
	var ms = global_node.get("menu_settings")
	return ms is Dictionary and bool((ms as Dictionary).get("fiber_optic_mode", false))


## Physical fiber-optic tether model: tracks real accumulated flight path from
## spool, checks periodic snag/wrap bends against obstacles, raises tension
## under high-speed sharp turns around cover, and snaps if spool depletes or
## tension exceeds breaking limit.
func _update_fiber_tether_physics(delta: float, drone_pos: Vector3) -> void:
	if not _fiber_has_prev:
		_fiber_prev_pos = drone_pos
		_fiber_anchor_pos = home_position + Vector3.UP * antenna_height
		_fiber_has_prev = true
		return
	var step_vec := drone_pos - _fiber_prev_pos
	var step_dist := step_vec.length()
	_fiber_prev_pos = drone_pos
	if step_dist > 0.02 and step_dist < 40.0:
		fiber_deployed_m += step_dist
		fiber_remaining_m = maxf(FIBER_SPOOL_LIMIT_M - fiber_deployed_m, 0.0)
	if fiber_remaining_m <= 0.0:
		fiber_tension = 1.0
		trigger_fiber_snap("spool_depleted")
		return

	var speed := step_dist / maxf(delta, 0.001)
	var target_tension := clampf(speed / 55.0, 0.0, 0.35)
	_fiber_snag_timer -= delta
	if _fiber_snag_timer <= 0.0:
		_fiber_snag_timer = 0.25
		if _fiber_anchor_pos.distance_to(drone_pos) > 8.0:
			var clear := _line_of_sight(_fiber_anchor_pos, drone_pos)
			if not clear:
				fiber_snag_count += 1
				# Record approximate bend anchor midway toward obstacle
				_fiber_anchor_pos = _fiber_anchor_pos.lerp(drone_pos, 0.45)
	if fiber_snag_count > 0:
		var bend_factor := clampf(float(fiber_snag_count) * 0.16, 0.0, 0.65)
		target_tension = clampf(target_tension + bend_factor * clampf(speed / 24.0, 0.2, 1.4), 0.0, 1.0)
	fiber_tension = lerpf(fiber_tension, target_tension, clampf(delta * 4.0, 0.0, 1.0))
	if fiber_tension >= 0.98 and speed > 28.0:
		trigger_fiber_snap("tether_snag_break")


func trigger_fiber_snap(_reason: String = "") -> void:
	if fiber_snapped:
		return
	fiber_snapped = true
	fiber_optic_active = false
	_unlimited_applied = false
	link_quality = 0.0
	signal_strength = 0.0
	bitrate_mbps = 1.0
	packet_loss = 1.0
	latency_spike = 1.0
	tear_amount = 1.0
	interference = 1.0
	latency_ms = 380.0
	blocked = true
	if not failsafe:
		failsafe = true
		failsafe_changed.emit(true)
	emit_signal("link_updated", 0.0)


func reset_fiber_state() -> void:
	fiber_snapped = false
	fiber_remaining_m = FIBER_SPOOL_LIMIT_M
	fiber_deployed_m = 0.0
	fiber_tension = 0.0
	fiber_snag_count = 0
	_fiber_has_prev = false
	_fiber_anchor_pos = home_position + Vector3.UP * antenna_height
	_unlimited_applied = false
	if is_fiber_optic_enabled():
		fiber_optic_active = true
		_apply_unlimited_link()


func _set_masts_visible(active: bool) -> void:
	for mast in _masts:
		if is_instance_valid(mast):
			mast.visible = active


## Perfect downlink and clean controls; used when link limits are disabled.
func _apply_unlimited_link() -> void:
	mobile_ew_active = false
	active_jammer_count = 0
	_unlimited_applied = true
	if failsafe:
		failsafe = false
		failsafe_changed.emit(false)
	link_quality = 1.0
	signal_strength = 1.0
	bitrate_mbps = 50.0
	packet_loss = 0.0
	latency_spike = 0.0
	tear_amount = 0.0
	interference = 0.0
	latency_ms = 18.0
	stick_jitter = Vector2.ZERO
	blocked = false
	in_ew = 0.0
	_below_timer = 0.0
	if _radio != null:
		_radio.set("input_latency_frames", 0)
	emit_signal("link_updated", link_quality)


func _evaluate_relay_los(home_ant: Vector3, drone_pos: Vector3) -> bool:
	if relay_node == null or not is_instance_valid(relay_node) or not relay_node.is_inside_tree():
		var tree := get_tree()
		if tree != null:
			relay_node = tree.get_first_node_in_group("friendly_relay_drone") as Node3D
	if relay_node == null or not is_instance_valid(relay_node):
		relay_distance_m = 0.0
		return false
	if relay_node.has_method("is_operational") and not bool(relay_node.call("is_operational")):
		return false
	var rpos: Vector3 = relay_node.call("get_relay_position") if relay_node.has_method("get_relay_position") else relay_node.global_position
	var rrange: float = float(relay_node.call("get_relay_range_m")) if relay_node.has_method("get_relay_range_m") else 780.0
	var d_home := home_ant.distance_to(rpos)
	var d_drone := rpos.distance_to(drone_pos)
	relay_distance_m = d_drone
	if d_home > rrange or d_drone > rrange:
		return false
	return _line_of_sight(home_ant, rpos) and _line_of_sight(rpos, drone_pos)


func _line_of_sight(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if _los_query == null:
		_los_query = PhysicsRayQueryParameters3D.new()
		_los_query.collision_mask = 1
		_los_query.collide_with_areas = false
	_los_query.from = from
	_los_query.to = to
	if _drone is CollisionObject3D:
		var rid := (_drone as CollisionObject3D).get_rid()
		if _los_exclude_rid != rid:
			_los_exclude_rid = rid
			_los_query.exclude = [rid]
	return not space.intersect_ray_into(_los_query, _los_result)


func get_link_state() -> Dictionary:
	return {
		"lq": link_quality,
		"signal": signal_strength,
		"bitrate": bitrate_mbps,
		"packet_loss": packet_loss,
		"latency_spike": latency_spike,
		"tear": tear_amount,
		"interference": interference,
		"latency_ms": latency_ms,
		"failsafe": failsafe,
		"blocked": blocked,
		"distance": distance_m,
		"ew": in_ew,
	}


func get_lq_percent() -> int:
	return int(round(link_quality * 100.0))


func get_status_text() -> String:
	if not limits_enabled:
		return "UNLIMITED"
	if failsafe:
		return "FAILSAFE"
	if link_quality < 0.2:
		return "CRITICAL"
	if link_quality < 0.45:
		return "WEAK"
	if link_quality < 0.75:
		return "OK"
	return "LINK"
