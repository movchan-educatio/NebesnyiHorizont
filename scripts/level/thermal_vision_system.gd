## Physical FLIR Thermal Signature Pass Controller (v2.1).
##
## Replaces simple RGB luma tinting with an authentic physical LWIR thermal pass:
##   - Assigns calibrated unshaded thermal signature materials to hot vehicles
##     (engines, hulls, rotors, radars), warm living infantry, AA guns, and
##     burning wrecks so they glow sharply even in midnight pitch darkness.
##   - Marks conventional tactical smoke screens as IR-transmissive via
##     BattlefieldDirector so FLIR cuts cleanly through vehicle smoke screens,
##     while solid concrete/canyon rock still properly occludes thermal rays.
##   - Restores every mesh's original material_override cleanly on FLIR disable
##     or scene exit with zero orphan nodes or material leaks.
class_name ThermalVisionSystem
extends Node

const THERMAL_SIG_SHADER: Shader = preload("res://shaders/thermal_signature.gdshader")
const BattlefieldDirectorScript := preload("res://combat/battlefield_director.gd")

## Physical temperatures in Kelvin mapped to normalized shader radiance [0..1]
const TEMP_AMBIENT_K := 288.0
const TEMP_WRECK_COOL_K := 340.0
const TEMP_INFANTRY_K := 310.0
const TEMP_VEHICLE_HULL_K := 375.0
const TEMP_VEHICLE_ENGINE_K := 485.0
const TEMP_BURNING_K := 620.0

var _thermal_active: bool = false
var _vision_mode: int = 0
var _refresh_accum: float = 0.0
## instance_id(MeshInstance3D) -> {mesh, orig_override}
var _overridden_meshes: Dictionary = {}

static var _thermal_mats: Dictionary = {}


static func clear_static_caches() -> void:
	_thermal_mats.clear()


func _exit_tree() -> void:
	_restore_all_materials()


func is_thermal_active() -> bool:
	return _thermal_active


func get_tracked_thermal_count() -> int:
	return _overridden_meshes.size()


## Called by BigLevel whenever VisionMode changes (0=NORMAL, 1=NVG, 2=WHITE_HOT, 3=BLACK_HOT).
func set_vision_mode(mode: int) -> void:
	_vision_mode = mode
	var want_flir := (mode == 2 or mode == 3)
	if want_flir == _thermal_active:
		if want_flir:
			refresh_thermal_signatures()
		return
	_thermal_active = want_flir
	set_process(want_flir)

	var director := BattlefieldDirectorScript.find_in_tree(self)
	if director != null:
		director.set_flir_active(want_flir)

	var tree := get_tree()
	if tree != null:
		for n in tree.get_nodes_in_group("recon_strike_chain"):
			if n != null and is_instance_valid(n) and n.has_method("set_flir_enabled"):
				n.call("set_flir_enabled", want_flir)

	if want_flir:
		refresh_thermal_signatures()
	else:
		_restore_all_materials()


func _process(delta: float) -> void:
	if not _thermal_active:
		return
	_refresh_accum += delta
	if _refresh_accum >= 0.35:
		_refresh_accum = 0.0
		refresh_thermal_signatures()


static func get_unit_kelvin(node: Node) -> float:
	if node == null or not is_instance_valid(node):
		return TEMP_AMBIENT_K
	var dead: bool = (node.get("is_destroyed") == true)
	if node.is_in_group("enemy_infantry"):
		return 296.0 if dead else TEMP_INFANTRY_K
	if node.is_in_group("vehicle"):
		if dead:
			return TEMP_BURNING_K
		if node.get("_fire_started") == true:
			return TEMP_BURNING_K
		if node.get("_smoke_started") == true:
			return TEMP_VEHICLE_ENGINE_K
		return TEMP_VEHICLE_HULL_K
	if node.is_in_group("aa_gun"):
		return TEMP_WRECK_COOL_K if dead else 420.0
	if node.is_in_group("friendly_relay_drone"):
		return 345.0
	if node.is_in_group("combat_target"):
		return TEMP_WRECK_COOL_K if dead else 365.0
	return TEMP_AMBIENT_K


static func kelvin_to_radiance(kelvin: float) -> float:
	if kelvin <= TEMP_AMBIENT_K:
		return 0.14
	if kelvin <= 315.0:
		# Living infantry stands out crisply against cold terrain
		return lerpf(0.72, 0.84, clampf((kelvin - 295.0) / 20.0, 0.0, 1.0))
	return clampf(0.84 + ((kelvin - 315.0) / 310.0) * 0.16, 0.84, 1.0)


static func _get_thermal_material(bucket_key: String, radiance: float, boost: float) -> ShaderMaterial:
	if _thermal_mats.has(bucket_key):
		return _thermal_mats[bucket_key] as ShaderMaterial
	var sm := ShaderMaterial.new()
	sm.shader = THERMAL_SIG_SHADER
	sm.set_shader_parameter("thermal_temp", clampf(radiance, 0.15, 1.0))
	sm.set_shader_parameter("hot_core_boost", boost)
	_thermal_mats[bucket_key] = sm
	return sm


func refresh_thermal_signatures() -> void:
	if not _thermal_active:
		return
	var tree := get_tree()
	if tree == null:
		return
	# Prune freed meshes first
	var dead_ids: Array = []
	for mid in _overridden_meshes.keys():
		var rec: Dictionary = _overridden_meshes[mid] as Dictionary
		if not is_instance_valid(rec["mesh"]):
			dead_ids.append(mid)
	for mid in dead_ids:
		_overridden_meshes.erase(mid)

	var seen_units: Dictionary = {}
	for grp in ["vehicle", "enemy_infantry", "aa_gun", "combat_target", "friendly_relay_drone"]:
		for raw in tree.get_nodes_in_group(grp):
			var u := raw as Node
			if u == null or not is_instance_valid(u) or not u.is_inside_tree():
				continue
			var uid := u.get_instance_id()
			if seen_units.has(uid):
				continue
			seen_units[uid] = true
			var k := get_unit_kelvin(u)
			var rad := kelvin_to_radiance(k)
			var bucket := "hot_%d" % int(round(rad * 20.0))
			var boost := 0.16 if u.is_in_group("vehicle") else 0.08
			var tmat := _get_thermal_material(bucket, rad, boost)
			_apply_thermal_to_subtree(u, tmat)


func _apply_thermal_to_subtree(node: Node, tmat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if not mi.name.begins_with("Shadow"):
			var mid := mi.get_instance_id()
			if not _overridden_meshes.has(mid):
				_overridden_meshes[mid] = {
					"mesh": mi,
					"orig_override": mi.material_override,
				}
			if mi.material_override != tmat:
				mi.material_override = tmat
	for c in node.get_children():
		_apply_thermal_to_subtree(c, tmat)


func _restore_all_materials() -> void:
	for mid in _overridden_meshes.keys():
		var rec: Dictionary = _overridden_meshes[mid] as Dictionary
		var mi: Variant = rec.get("mesh", null)
		if mi is MeshInstance3D and is_instance_valid(mi):
			(mi as MeshInstance3D).material_override = rec.get("orig_override", null) as Material
	_overridden_meshes.clear()
