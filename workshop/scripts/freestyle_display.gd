extends RefCounted

## Per-instance finishes for static exhibits. Never edit shared GLB resources.
const Library = preload("res://workshop/scripts/workshop_texture_library.gd")
const Shell = preload("res://workshop/shaders/freestyle_stock.gdshader")
const ACCENTS := {10: Color("48977e"), 11: Color("c27840"), 12: Color("447fad")}
const LAYERS := {"carbon": "carbon_twill", "strap": "fabric_weave",
	"battery": "abs_grain", "accent": "brushed_metal", "duct": "abs_grain"}
const HARDWARE := {
	"motor_bell": ["505966", 0.72, 0.36], "motor_hw": ["a1a8b0", 0.78, 0.32],
	"metal": ["878f9a", 0.76, 0.36], "camera_housing": ["383f4b", 0.45, 0.41],
	"antenna_cap": ["353e48", 0.12, 0.52], "antenna_mast": ["41454c", 0.25, 0.53],
	"landing_pad": ["33363c", 0.0, 0.77], "wire": ["343945", 0.0, 0.56],
	"copper": ["bb7043", 0.72, 0.35], "solder_brass": ["bc9255", 0.75, 0.38],
	"pcb_silver": ["aca99f", 0.58, 0.43],
}

static var _layer_cache: Dictionary = {}
static var _std_cache: Dictionary = {}
static var _grim_cam_mats: Dictionary = {}

static func clear_caches() -> void:
	_layer_cache.clear()
	_std_cache.clear()
	_grim_cam_mats.clear()

static func prepare(model: Node3D, idx: int) -> void:
	if idx == 0:
		_grim_camera(model)
	if not ACCENTS.has(idx):
		return
	var prefix := "Uman_Freestyle_%d_" % (3 + 2 * (idx - 10))
	var q_lvl := QualityManager.level()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.mesh.get_surface_count():
			continue
		var src := mi.get_active_material(0) as StandardMaterial3D
		if not src or not src.resource_name.begins_with(prefix):
			continue
		var part := src.resource_name.trim_prefix(prefix)
		if part in LAYERS:
			var aabb := mi.get_aabb()
			var c := aabb.get_center()
			var s := aabb.size
			var lkey := "%d:%s:%d:%.4f,%.4f,%.4f:%.4f,%.4f,%.4f" % [
				idx, part, q_lvl, c.x, c.y, c.z, s.x, s.y, s.z
			]
			var mat := _layer_cache.get(lkey, null) as ShaderMaterial
			if mat == null:
				mat = ShaderMaterial.new()
				mat.shader = Shell
				mat.resource_name = src.resource_name
				var detail := Library.get_detail_maps(LAYERS[part])
				mat.set_shader_parameter("grain", detail.mask)
				mat.set_shader_parameter("relief", detail.normal)
				mat.set_shader_parameter("layer", LAYERS.keys().find(part))
				mat.set_shader_parameter("ink", ACCENTS[idx])
				mat.set_shader_parameter("center", c)
				mat.set_shader_parameter("span", s)
				_layer_cache[lkey] = mat
			mi.material_override = mat
		elif part in HARDWARE or part in ["prop_tip", "prop_blade"]:
			var skey := "%d:%s:%d" % [idx, part, src.get_instance_id()]
			var mat := _std_cache.get(skey, null) as StandardMaterial3D
			if mat == null:
				mat = src.duplicate() as StandardMaterial3D
				mat.clearcoat_enabled = false
				mat.metallic_specular = 0.36
				if part in HARDWARE:
					var recipe: Array = HARDWARE[part]
					mat.albedo_color = Color(recipe[0])
					mat.metallic = recipe[1]
					mat.roughness = recipe[2]
				else:
					var smoke := Color("252c36")
					mat.albedo_color = Color(smoke.lerp(ACCENTS[idx], 0.36) if part == "prop_tip" else smoke, 0.95)
					mat.render_priority = 2
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
					mat.cull_mode = BaseMaterial3D.CULL_BACK
					mat.roughness = 0.49
					mat.metallic = 0.04
					mat.metallic_specular = 0.27
				_std_cache[skey] = mat
			mi.material_override = mat


# The original exhibit has two cheeks and an empty bay. Use the same protected
# lens and housing zones as native cameras so a workshop swap hides both.
static func _grim_camera(model: Node3D) -> void:
	var left := model.find_child("Upgrade_Grim7_CamCheek_-1", true, false) as MeshInstance3D
	var right := model.find_child("Upgrade_Grim7_CamCheek_1", true, false) as MeshInstance3D
	if not left or not right or model.has_node("GrimCamera"):
		return
	var a := left.transform * left.get_aabb()
	var b := right.transform * right.get_aabb()
	var pivot := Node3D.new()
	pivot.name = "GrimCamera"
	model.add_child(pivot)
	# The cheek nodes sit behind the carbon nose on the original GLB.
	pivot.position = (a.get_center() + b.get_center()) * 0.5 + Vector3(0, 0.002, -0.047)
	pivot.scale = Vector3.ONE * a.size.z / 0.016
	var meshes := preload("res://workshop/scripts/workshop_part_meshes.gd").get_camera_meshes("micro_19mm")
	for part in ["body", "bezel", "lens"]:
		var mi := MeshInstance3D.new()
		mi.name = "FPV_Camera_" + part
		mi.mesh = meshes[part]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _grim_cam_mats.get(part, null) as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_color = Color("737e89") if part == "bezel" else Color("272d36")
			mat.metallic = 0.74 if part == "bezel" else 0.18
			mat.roughness = 0.33 if part == "bezel" else 0.46
			_grim_cam_mats[part] = mat
		mi.material_override = mat
		pivot.add_child(mi)
