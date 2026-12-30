extends RefCounted

## Stock finishes use small dedicated pipelines. Reuse the manager's instance cache
## and factory snapshot so changing styles never writes to shared GLB resources.
const Config = preload("res://workshop/resources/drone_configuration.gd")
const Classifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const IDS := ["liquid_mercury", "aurora_opal"]
const MERCURY = preload("res://workshop/shaders/liquid_mercury.gdshader")
const OPAL = preload("res://workshop/shaders/aurora_opal.gdshader")
const ROTOR = preload("res://workshop/shaders/mythic_rotor.gdshader")
const TRIM = preload("res://workshop/shaders/mythic_trim.gdshader")
const MATTE := 2
const MOTOR := 4
const BLADE := 8
const CORE := 11
const HARDWARE := 12


static func _material(cache: Dictionary, key: String, shader: Shader, finish: String,
		role: int, color: Color) -> ShaderMaterial:
	var mat := cache.get(key) as ShaderMaterial
	if mat == null or mat.shader != shader:
		mat = ShaderMaterial.new()
		mat.shader = shader
		cache[key] = mat
	mat.set_shader_parameter("finish_id", Config.FINISHES.find(finish))
	mat.set_shader_parameter("finish_zone", role)
	mat.set_shader_parameter("base_color", color)
	if shader == TRIM or shader == ROTOR:
		mat.set_shader_parameter("opal", finish == "aurora_opal")
	return mat


static func bind_electronics(mi: MeshInstance3D, zone: String, finish: String, cache: Dictionary) -> bool:
	if zone not in ["protected_copper", "protected_tech"] or mi.mesh.get_surface_count() != 1:
		return false
	var part := String(mi.name).to_lower()
	if Classifier._is_payload_warhead_mesh(part) or mi.has_meta("workshop_protected_zone"):
		return false
	var src := mi.mesh.surface_get_material(0)
	var label := src.resource_name.to_lower() if src else ""
	var role := 0
	if zone == "protected_copper" or part.begins_with("fc_") or part.ends_with("_pcb_silver") \
			or part.ends_with("_solder_brass") or label in ["capacitor", "solder", "chip", "pcb"]:
		role = CORE
	elif "xt60" in part or "xt60" in label or "batt_conn" in part or "conn_batt" in part \
			or "battery_plug" in part or "wire" in part or label.begins_with("wire_") \
			or "cable" in part or "lead" in part or part.begins_with("provod") or part.ends_with("vtxstem"):
		role = MATTE
	else:
		return false
	# Freestyle groups the XT60 housing, wire insulation and PCB substrate together.
	var color := Color("111318") if role == MATTE else Color("263344")
	mi.material_override = _material(cache, "mythic_tech_%d" % role, TRIM, finish, role, color)
	return true


static func bind_surface(mi: MeshInstance3D, slot: int, zone: String, style: Dictionary,
		finish: String, snap: Dictionary, cache: Dictionary) -> void:
	var opal := finish == "aurora_opal"
	var shader: Shader = OPAL if opal else MERCURY
	var part := String(mi.name).to_lower()
	var color := Color.from_string(style.get("color", "#FFFFFF"), Color.WHITE)
	var role := 1 if zone == "battery" else 3
	if zone.begins_with("propellers_") and not "_nut" in part:
		shader = ROTOR
		role = BLADE
	elif zone == "battery_strap" or zone == "landing_gear" or "buckle" in part or "cable" in part \
			or (zone == "antenna" and ("mast" in part or "whip" in part or "mount" in part)):
		shader = TRIM
		role = MATTE
		if zone not in ["battery_strap", "landing_gear"]:
			color = Color("111318")
	elif zone in ["camera_housing", "accent"] or "stencil" in part or "label" in part:
		shader = TRIM
		role = HARDWARE
		color = Color("373B4A") if opal else Color("586069")
	elif zone == "motors" or zone == "hardware" or zone.begins_with("propellers_"):
		shader = TRIM
		role = MOTOR if zone == "motors" else HARDWARE
		if zone.begins_with("propellers_"):
			color = Color("717885")
		if "motor" in part and ("vent" in part or "stator" in part):
			role = CORE
	elif zone == "antenna":
		role = 7

	var key := "%d:%d" % [mi.get_instance_id(), slot]
	var mat := _material(cache, key, shader, finish, role, color)
	if shader == ROTOR:
		mat.set_shader_parameter("legacy_profile", part == "newpropmesh")
		mat.set_shader_parameter("drone_space_xf", snap["drone_space_xf"])
	elif role == MOTOR and "bell" in part:
		# Normalized axial coordinate for a light ring on sealed as well as open bells.
		var xf: Transform3D = snap["drone_space_xf"]
		var bounds := xf * mi.get_aabb()
		var up := xf.basis.transposed().y
		mat.set_shader_parameter("band_axis", Vector4(up.x, up.y, up.z, xf.origin.y - bounds.position.y)
				/ maxf(bounds.size.y, 0.00001))
	elif shader != TRIM:
		mat.set_shader_parameter("drone_space_xf", snap["drone_space_xf"])
		if opal:
			var box: AABB = snap["drone_space_xf"] * mi.get_aabb()
			mat.set_shader_parameter("center_y", box.get_center().y)
	if mi.mesh.get_surface_count() == 1:
		mi.material_override = mat
		mi.set_surface_override_material(0, null)
	else:
		mi.material_override = null
		mi.set_surface_override_material(slot, mat)
