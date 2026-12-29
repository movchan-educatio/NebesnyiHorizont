## Modular Armor Hitbox, Cope Cage ("Mangal") Countermeasure & Battle Damage Assessment (BDA).
##
## Evaluates directional armor zones & internal vehicle modules in the vehicle's
## local frame (-Z forward, +Z rear engine, +Y roof/turret) and models welded
## anti-drone slat cages ("cope cages") that mitigate top-down hits until
## breached while leaving low-angle rear/flank dive vectors exposed.
class_name ArmorHitbox
extends RefCounted

enum Zone {
	FRONT_GLACIS = 0,
	SIDE_SKIRT = 1,
	REAR_ENGINE = 2,
	ROOF_HATCH = 3,
	AMMO_RACK = 4,
	OPTICS_RADAR = 5,
	COPE_CAGE = 6,
	AIRFRAME = 7,
}

const ZONE_META := {
	Zone.FRONT_GLACIS: {"code": "FRONT_GLACIS", "ua": "ЛОБОВА БРОНЯ", "en": "FRONTAL GLACIS"},
	Zone.SIDE_SKIRT: {"code": "SIDE_SKIRT", "ua": "БОРТОВИЙ ЕКРАН", "en": "SIDE SKIRT"},
	Zone.REAR_ENGINE: {"code": "REAR_ENGINE", "ua": "МОТОРНИЙ ВІДСІК (МТВ)", "en": "ENGINE DECK"},
	Zone.ROOF_HATCH: {"code": "ROOF_HATCH", "ua": "ДАХ БАШТИ / ЛЮК", "en": "TURRET ROOF"},
	Zone.AMMO_RACK: {"code": "AMMO_RACK", "ua": "БОЄКОМПЛЕКТ (БК)", "en": "AMMO RACK"},
	Zone.OPTICS_RADAR: {"code": "OPTICS_RADAR", "ua": "ОПТИКА / РЛС", "en": "OPTICS / RADAR"},
	Zone.COPE_CAGE: {"code": "COPE_CAGE", "ua": "АНТИДРОНОВИЙ «МАНГАЛ»", "en": "COPE CAGE SLAT"},
	Zone.AIRFRAME: {"code": "AIRFRAME", "ua": "ПЛАНЕР / СИЛОВА", "en": "AIRFRAME"},
}

## Vehicle armor profile constants (synced with Vehicle.Kind indices).
const KIND_TANK := 0
const KIND_APC := 1
const KIND_TRUCK := 2
const KIND_BMP := 3
const KIND_SAM := 4
const KIND_HELI := 5
const KIND_SHAHED := 6

var vehicle_kind: int = KIND_TANK
var hull_box: Vector3 = Vector3(4.32, 2.88, 9.12)
var has_cope_cage: bool = false
var cope_cage_max_hp: float = 220.0
var cope_cage_hp: float = 0.0
var cope_cage_breached: bool = false

var engine_damaged: bool = false
var ammo_rack_hit: bool = false
var optics_destroyed: bool = false
var hit_count: int = 0
var last_bda: Dictionary = {}

var _cage_root: Node3D = null
var _cage_bars: Array[MeshInstance3D] = []
static var _shared_cage_mat: StandardMaterial3D = null
static var _shared_breached_mat: StandardMaterial3D = null


static func clear_static_caches() -> void:
	_shared_cage_mat = null
	_shared_breached_mat = null


func configure(p_kind: int, p_box: Vector3, equip_cope_cage: bool = false) -> void:
	vehicle_kind = p_kind
	hull_box = Vector3(maxf(p_box.x, 1.5), maxf(p_box.y, 1.2), maxf(p_box.z, 2.5))
	has_cope_cage = equip_cope_cage
	cope_cage_max_hp = 260.0 if p_kind == KIND_TANK else 180.0
	cope_cage_hp = cope_cage_max_hp if equip_cope_cage else 0.0
	cope_cage_breached = not equip_cope_cage
	engine_damaged = false
	ammo_rack_hit = false
	optics_destroyed = false
	hit_count = 0
	last_bda = {}


## Attaches a lightweight procedural steel slat cage ("mangal") over the turret/roof.
func attach_cope_cage_mesh(owner_node: Node3D) -> Node3D:
	if not has_cope_cage or owner_node == null or not is_instance_valid(owner_node):
		return null
	if _cage_root != null and is_instance_valid(_cage_root):
		return _cage_root
	if _shared_cage_mat == null:
		_shared_cage_mat = StandardMaterial3D.new()
		_shared_cage_mat.albedo_color = Color(0.24, 0.25, 0.22)
		_shared_cage_mat.metallic = 0.72
		_shared_cage_mat.roughness = 0.58
	if _shared_breached_mat == null:
		_shared_breached_mat = StandardMaterial3D.new()
		_shared_breached_mat.albedo_color = Color(0.11, 0.09, 0.08)
		_shared_breached_mat.metallic = 0.45
		_shared_breached_mat.roughness = 0.88

	var root := Node3D.new()
	root.name = "CopeCage"
	var cage_w := hull_box.x * 0.78
	var cage_l := hull_box.z * 0.54
	var base_y := hull_box.y * 0.76
	var top_y := hull_box.y + 0.92
	var strut_h := maxf(top_y - base_y, 0.7)
	var half_w := cage_w * 0.5
	var half_l := cage_l * 0.5

	# 4 corner vertical steel posts
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.08, strut_h, 0.08)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			post.mesh = post_mesh
			post.material_override = _shared_cage_mat
			post.position = Vector3(sx * half_w, base_y + strut_h * 0.5, sz * half_l)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(post)
			_cage_bars.append(post)

	# Perimeter roof frame + slat grill bars across the top
	var long_bar := BoxMesh.new()
	long_bar.size = Vector3(0.07, 0.07, cage_l + 0.14)
	for i in range(5):
		var frac := -1.0 + 2.0 * float(i) / 4.0
		var bar := MeshInstance3D.new()
		bar.mesh = long_bar
		bar.material_override = _shared_cage_mat
		bar.position = Vector3(frac * half_w, top_y, 0.0)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
		_cage_bars.append(bar)

	var cross_bar := BoxMesh.new()
	cross_bar.size = Vector3(cage_w + 0.14, 0.06, 0.07)
	for j in range(6):
		var frac_z := -1.0 + 2.0 * float(j) / 5.0
		var cbar := MeshInstance3D.new()
		cbar.mesh = cross_bar
		cbar.material_override = _shared_cage_mat
		cbar.position = Vector3(0.0, top_y + 0.04, frac_z * half_l)
		cbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cbar)
		_cage_bars.append(cbar)

	# Angled upper side screens (classic FPV grill skirt on cage sides)
	var side_mesh := BoxMesh.new()
	side_mesh.size = Vector3(0.05, 0.42, cage_l)
	for sx in [-1.0, 1.0]:
		var skirt := MeshInstance3D.new()
		skirt.mesh = side_mesh
		skirt.material_override = _shared_cage_mat
		skirt.position = Vector3(sx * (half_w + 0.12), top_y - 0.16, 0.0)
		skirt.rotation.z = sx * deg_to_rad(-22.0)
		skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(skirt)
		_cage_bars.append(skirt)

	owner_node.add_child(root)
	_cage_root = root
	return root


func _deform_breached_cage() -> void:
	if _cage_root == null or not is_instance_valid(_cage_root):
		return
	var idx := 0
	for bar in _cage_bars:
		if not is_instance_valid(bar):
			continue
		bar.material_override = _shared_breached_mat
		if idx % 3 == 0:
			bar.rotation_degrees += Vector3(14.0, 8.0, -24.0)
			bar.position.y -= 0.18
		elif idx % 5 == 0:
			bar.visible = false
		idx += 1


## Evaluates a hit in vehicle-local coordinates (before node scaling or already in unscaled hull frame).
## Returns a full BDA dictionary with multiplier, applied damage, subsystem effects, and localized labels.
func evaluate_hit(local_hit: Vector3, raw_damage: float,
		is_top_attack: bool = false) -> Dictionary:
	hit_count += 1
	var heavy_armor := vehicle_kind == KIND_TANK
	var medium_armor := vehicle_kind in [KIND_BMP, KIND_APC, KIND_SAM]
	var air_unit := vehicle_kind in [KIND_HELI, KIND_SHAHED]

	var zone := Zone.SIDE_SKIRT
	var mult := 1.0
	var cage_blocked := false
	var cage_just_breached := false
	var subsystem_effect := ""
	var bonus_points := 0
	var critical := false

	if air_unit:
		zone = Zone.AIRFRAME
		mult = 1.15
		if local_hit.z > hull_box.z * 0.22:
			zone = Zone.REAR_ENGINE
			mult = 1.55
			subsystem_effect = "ENGINE_FIRE"
			critical = true
			bonus_points = 75
	else:
		var half_x := hull_box.x * 0.5
		var half_z := hull_box.z * 0.5
		var top_y := hull_box.y * 0.78
		var norm_x := local_hit.x / maxf(half_x, 0.5)
		var norm_z := local_hit.z / maxf(half_z, 0.5)
		var hit_above_roof := local_hit.y >= top_y or is_top_attack

		# 1. Cope Cage intercept check: intercepts high-angle / roof hits within the
		# turret cage footprint while leaving low-angle rear engine / under-cage gaps open.
		var in_cage_footprint := absf(norm_x) <= 0.92 and absf(norm_z) <= 0.72
		if has_cope_cage and not cope_cage_breached and hit_above_roof and in_cage_footprint \
				and local_hit.y >= hull_box.y * 0.85:
			zone = Zone.COPE_CAGE
			cage_blocked = true
			cope_cage_hp = maxf(0.0, cope_cage_hp - raw_damage)
			mult = 0.36 if heavy_armor else 0.44
			if cope_cage_hp <= 0.0:
				cope_cage_breached = true
				cage_just_breached = true
				subsystem_effect = "CAGE_BREACHED"
				bonus_points = 60
				_deform_breached_cage()
			else:
				subsystem_effect = "CAGE_ABSORBED"
		# 2. Optics / SAM Radar mast (upper turret front / elevated sensor pod)
		elif (vehicle_kind == KIND_SAM and local_hit.y >= hull_box.y * 0.72 and absf(norm_z) <= 0.55) \
				or (local_hit.y >= hull_box.y * 0.76 and norm_z < -0.15 and norm_z > -0.68 and absf(norm_x) <= 0.55):
			zone = Zone.OPTICS_RADAR
			mult = 1.35
			if not optics_destroyed:
				optics_destroyed = true
				subsystem_effect = "OPTICS_DESTROYED"
				bonus_points = 85
				critical = true
		# 3. Rear Engine Deck (+Z is rear in Vehicle frame where nose is -Z)
		elif norm_z >= 0.42:
			zone = Zone.REAR_ENGINE
			mult = 1.75 if (heavy_armor or medium_armor) else 1.45
			critical = true
			if not engine_damaged:
				engine_damaged = true
				subsystem_effect = "MOBILITY_KILL"
				bonus_points = 95
			else:
				subsystem_effect = "ENGINE_FIRE"
		# 4. Ammo Rack (mid-hull / turret bustle side)
		elif absf(norm_z) <= 0.36 and absf(norm_x) >= 0.32 and local_hit.y >= hull_box.y * 0.42:
			zone = Zone.AMMO_RACK
			mult = 1.90 if heavy_armor else 1.70
			critical = true
			if not ammo_rack_hit:
				ammo_rack_hit = true
				subsystem_effect = "AMMO_COOKOFF"
				bonus_points = 120
		# 5. Turret Roof / Top Hatch (unprotected or after cage breached)
		elif hit_above_roof and absf(norm_z) <= 0.52:
			zone = Zone.ROOF_HATCH
			mult = 1.55 if heavy_armor else 1.40
			critical = true
			bonus_points = 70
			subsystem_effect = "TOP_PENETRATION"
		# 6. Heavy Frontal Glacis (-Z nose)
		elif norm_z <= -0.45:
			zone = Zone.FRONT_GLACIS
			mult = 0.55 if heavy_armor else (0.72 if medium_armor else 0.95)
			subsystem_effect = "ARMOR_DEFLECTED" if heavy_armor else ""
		# 7. Side Skirts / Hull Flank
		else:
			zone = Zone.SIDE_SKIRT
			mult = 0.92 if heavy_armor else 1.05

	var applied := maxf(raw_damage * mult, 1.0)
	var meta: Dictionary = ZONE_META.get(zone, ZONE_META[Zone.SIDE_SKIRT]) as Dictionary
	var bda := {
		"zone": zone,
		"zone_code": str(meta["code"]),
		"zone_ua": str(meta["ua"]),
		"zone_en": str(meta["en"]),
		"multiplier": mult,
		"raw_damage": raw_damage,
		"applied_damage": applied,
		"cage_blocked": cage_blocked,
		"cage_destroyed": cage_just_breached,
		"cage_hp_left": cope_cage_hp,
		"subsystem_effect": subsystem_effect,
		"bonus_points": bonus_points,
		"critical": critical,
		"optics_destroyed": optics_destroyed,
		"engine_damaged": engine_damaged,
		"ammo_rack_hit": ammo_rack_hit,
	}
	last_bda = bda
	return bda


static func format_bda_toast(bda: Dictionary, is_en: bool) -> String:
	var zone_lbl := str(bda.get("zone_en" if is_en else "zone_ua", ""))
	var effect := str(bda.get("subsystem_effect", ""))
	var effect_lbl := ""
	match effect:
		"CAGE_ABSORBED":
			effect_lbl = "CAGE ABSORBED" if is_en else "МАНГАЛ ПОГЛИНУВ УДАР"
		"CAGE_BREACHED":
			effect_lbl = "COPE CAGE BREACHED!" if is_en else "МАНГАЛ ПРОБИТО!"
		"MOBILITY_KILL":
			effect_lbl = "MOBILITY KILL" if is_en else "ВТРАТА ХОДУ"
		"ENGINE_FIRE":
			effect_lbl = "ENGINE FIRE" if is_en else "ПОЖЕЖА МТВ"
		"AMMO_COOKOFF":
			effect_lbl = "AMMO RACK COOKOFF!" if is_en else "ДЕТОНАЦІЯ БК!"
		"OPTICS_DESTROYED":
			effect_lbl = "OPTICS / RADAR DISABLED" if is_en else "ОПТИКУ / РЛС ВИВЕДЕНО"
		"TOP_PENETRATION":
			effect_lbl = "TOP ARMOR PENETRATION" if is_en else "ПРОБИТТЯ ДАХУ"
		"ARMOR_DEFLECTED":
			effect_lbl = "HEAVY FRONTAL ARMOR" if is_en else "РИКОШЕТ / ЛОБОВА БРОНЯ"
	var mult := float(bda.get("multiplier", 1.0))
	if effect_lbl.is_empty():
		return "BDA: %s (×%.2f)" % [zone_lbl, mult]
	return "BDA: %s · %s (×%.2f)" % [zone_lbl, effect_lbl, mult]
