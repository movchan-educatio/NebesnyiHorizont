## Background battle atmosphere for the frontline combat maps: distant
## explosions, burning impacts and the occasional enemy shell hitting a
## destructible structure.  Purely decorative except for the shell hits, which
## damage buildings through the normal explosion damage pass.
class_name AmbientBattle
extends Node3D

const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const TerrainScript = preload("res://scripts/util/terrain_height_query.gd")

var map_name := ""
var drone: Node3D = null
## MEDIUM doubles this so distant blasts/smoke are half as frequent.
var rate_scale := 1.0
var _timer := 0.8


func _process(delta: float) -> void:
	if Audio != null and Audio.has_method("is_loading_muted") and Audio.is_loading_muted():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(7.0, 14.0) * rate_scale
	# Rotate through small arms, suppressive bursts, autocannon and tank rounds
	# so the horizon does not repeat one rifle loop forever.
	var pick := randf()
	if pick < 0.28:
		_distant_gunfire()
	elif pick < 0.52:
		_distant_mg_burst()
	elif pick < 0.76:
		_distant_autocannon()
	else:
		_distant_cannon()
	if randf() < 0.55:
		_distant_artillery()


## Random position on the horizon, relative to the player when available.
func _distant_position(r_min: float, r_max: float) -> Vector3:
	var base := drone.global_position if is_instance_valid(drone) else Vector3.ZERO
	var angle := randf() * TAU
	var radius := randf_range(r_min, r_max)
	var p := Vector3(base.x + cos(angle) * radius, 0.0,
			base.z + sin(angle) * radius)
	p.y = TerrainScript.height_at(map_name, p.x, p.z) + 1.0
	return p


func _distant_mg_burst() -> void:
	CombatSfxScript.play_mg_burst(self, _distant_position(180.0, 440.0), -19.0)


func _distant_autocannon() -> void:
	CombatSfxScript.play_autocannon(self, _distant_position(220.0, 480.0), -18.0)


func _distant_cannon() -> void:
	CombatSfxScript.play_cannon(self, _distant_position(260.0, 540.0), -17.0)


## Distant artillery audio only.  Spawning the full explosion/smoke VFX here
## compiled particle shaders in mid-flight and caused a 0.3-0.4 s freeze on the
## first ambient blast; the gunfire/rumble gives the atmosphere without it.
func _distant_artillery() -> void:
	var base := drone.global_position if is_instance_valid(drone) else Vector3.ZERO
	var angle := randf() * TAU
	var radius := randf_range(150.0, 520.0)
	var x := base.x + cos(angle) * radius
	var z := base.z + sin(angle) * radius
	var y := TerrainScript.height_at(map_name, x, z)
	CombatSfxScript.play_artillery(self, Vector3(x, y + 0.4, z), -9.0)


## A short burst of small-arms fire somewhere on the horizon: the valley feels
## alive even when the player is far from the objectives.
func _distant_gunfire() -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var base := drone.global_position if is_instance_valid(drone) else Vector3.ZERO
	var angle := randf() * TAU
	var radius := randf_range(180.0, 480.0)
	var p := Vector3(base.x + cos(angle) * radius, 0.0,
			base.z + sin(angle) * radius)
	p.y = TerrainScript.height_at(map_name, p.x, p.z) + 1.0
	for _i in range(randi_range(3, 6)):
		CombatSfxScript.play_rifle(self, p + Vector3(
				randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0)), -19.0)
		await tree.create_timer(randf_range(0.07, 0.14)).timeout
		if not is_inside_tree() or not is_instance_valid(self):
			return


func _spawn_distant_blast() -> void:
	if not is_inside_tree():
		return
	var base := drone.global_position if is_instance_valid(drone) else Vector3.ZERO
	var angle := randf() * TAU
	var radius := randf_range(150.0, 520.0)
	var x := base.x + cos(angle) * radius
	var z := base.z + sin(angle) * radius
	var y := TerrainScript.height_at(map_name, x, z)
	var at := Vector3(x, y + 0.4, z)
	ExplosionScript.spawn(self, at, randf_range(5.0, 8.5), 0.0)
	if randf() < 0.6:
		ExplosionScript.smoke_column(self, at + Vector3.UP * 2.0,
				randf_range(18.0, 30.0))
	# A low artillery rumble instead of a second close-range boom: distant
	# explosions should be felt more than heard.
	CombatSfxScript.play_artillery(self, at, -9.0)


## Enemy armour periodically shells the ruins: this is what makes buildings
## collapse even if the player only watches.  Only "destructible" nodes are
## targeted, never mission-critical vehicles/infantry.
func _shell_building() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var candidates := tree.get_nodes_in_group("destructible")
	if candidates.is_empty():
		return
	var target: Node3D = null
	for _i in range(8):
		var pick := candidates[randi() % candidates.size()] as Node3D
		if pick != null and is_instance_valid(pick) and not (pick.get("is_destroyed") == true):
			target = pick
			break
	if target == null:
		return
	var offset := Vector3(randf_range(-14.0, 14.0), 0.0, randf_range(-14.0, 14.0))
	var at := target.global_position + offset
	at.y = TerrainScript.height_at(map_name, at.x, at.z) + 0.4
	# Visual-only ambient shell: applying real damage here destroyed a
	# building in the middle of a flight and produced a 0.3-0.4 s collapse
	# hitch.  Player weapons still destroy these buildings normally.
	ExplosionScript.spawn(self, at, 8.0, 0.0)
	CombatSfxScript.play_cannon(self, at, -7.0)
