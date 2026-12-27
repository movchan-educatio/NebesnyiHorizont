extends RefCounted

const GRAPHICS := preload("res://shaders/hull_graphics.gdshader")
const PARTS := ["body", "props", "motors", "pattern", "pattern_color", "sticker"]
# Minimum, maximum and default in percent.
const PLACEMENT := {"scale_pct": [40, 175, 100], "offset_x": [-100, 100, 0], "offset_y": [-100, 100, 0]}
const Art := preload("res://scripts/util/PaintArtwork.gd")
const PATTERNS := ["none", "racing", "checks", "chevron", "shard", "pulse", "drift"]
const STICKERS := ["none", "bolt", "fox", "orbit", "fang", "bot", "flare"]
const LEGACY_STICKERS := {"star": "fox", "flag": "orbit"}
const REWARDS := {"mint": 1, "copper": 5, "gold": 10}
const REWARD_NAMES := {"mint": ["Неон", "Neon"], "copper": ["Мідь", "Copper"], "gold": ["Золото", "Gold"]}
# Diameters in normalized hull space, fitted to each battery or canopy.
const BADGE_SIZES := [0.14, 0.145, 0.135, 0.18, 0.19, 0.135, 0.125, 0.108,
		0.108, 0.108, 0.162, 0.185, 0.165, 0.114, 0.114, 0.18]
const COLORS := {
	"stock": Color("777e88"), "ice": Color("e6f3ff"), "sun": Color("ffce25"),
	"ember": Color("ff4926"), "berry": Color("ff227c"), "aqua": Color("08d8bc"),
	"sky": Color("327eff"), "violet": Color("904aff"), "ink": Color("293451"),
	"ruby": Color("ce1438"), "jade": Color("00866f"),
	"mint": Color("99ff29"), "copper": Color("ed854e"), "gold": Color("ffc453")
}
const ACCENTS := {
	"stock": Color("ff612e"), "ice": Color("ff344a"), "sun": Color("ff5120"),
	"ember": Color("ffda37"), "berry": Color("5effea"), "aqua": Color("ecff58"),
	"sky": Color("4affd6"), "violet": Color("ff5289"), "ink": Color("18f2ff"),
	"ruby": Color("ffad39"), "jade": Color("b9ff40"), "mint": Color("9140ff"),
	"copper": Color("40ffde"), "gold": Color("dc3827")
}


static func options(part: String) -> Array:
	if part == "pattern":
		return PATTERNS
	if part == "sticker":
		return STICKERS
	return COLORS.keys()


static func available(index: int, part: String) -> bool:
	return part in PLACEMENT or (part in PARTS and (part not in ["props", "motors"] or DroneCatalog.is_uman(index)))


static func choices(index: int) -> Dictionary:
	var saved: Variant = Global.menu_settings.get("freestyle_paint", {})
	var values: Variant = saved.get(str(index), {}) if saved is Dictionary and FullVersion.style_allowed(false) else {}
	var result := {}
	for part in PARTS:
		var fallback: String = options(part)[0]
		var key := str(values.get(part, fallback)) if values is Dictionary else fallback
		if part == "sticker":
			key = LEGACY_STICKERS.get(key, key)
		if not available(index, part) or key not in options(part) or (not FullVersion.owned and key in REWARDS and Global.course_finishes() < REWARDS[key]):
			key = fallback
		result[part] = key
	for field in PLACEMENT:
		var limits: Array = PLACEMENT[field]
		var raw: Variant = values.get(field) if values is Dictionary else null
		result[field] = clampi(raw, limits[0], limits[1]) if raw is int else limits[2]
	return result


static func select(index: int, part: String, key: String) -> void:
	var values := choices(index)
	values[part] = key
	save(index, values)


static func save(index: int, values: Dictionary) -> bool:
	if not FullVersion.style_allowed(false):
		return false
	if index < 0 or index >= DroneCatalog.count() or not Progress.is_unlocked(Progress.drone_unlock_id(index)):
		return false
	if values.size() != PARTS.size() + PLACEMENT.size():
		return false
	for field in PLACEMENT:
		if not values.get(field) is int or values[field] < PLACEMENT[field][0] or values[field] > PLACEMENT[field][1]:
			return false
	var count := Global.course_finishes()
	for part in PARTS:
		var key := str(values.get(part, ""))
		if key not in options(part) or (not FullVersion.owned and count < int(REWARDS.get(key, 0))):
			return false
		if not available(index, part) and key != "stock":
			return false
	if not Global.menu_settings.get("freestyle_paint") is Dictionary:
		Global.menu_settings["freestyle_paint"] = {}
	var styles: Dictionary = Global.menu_settings["freestyle_paint"]
	var previous: Variant = styles.get(str(index))
	styles[str(index)] = values.duplicate()
	if Global.save_menu_settings() != OK:
		if previous == null:
			styles.erase(str(index))
		else:
			styles[str(index)] = previous
		return false
	return true


static func _part(label: String) -> String:
	if label.begins_with("propeller_") or label == "FpvPropBlurDisk":
		return "props"
	if label.begins_with("motor_"):
		return "motors"
	if label.ends_with("_accent") or label.ends_with("_duct") or label.ends_with("_carbon"):
		return "body"
	return ""


static func apply(model: Node3D, index: int, preview: Dictionary = {}) -> void:
	var values := choices(index) if preview.is_empty() else preview
	var freestyle := DroneCatalog.is_uman(index)
	if freestyle:
		_tint(model, values)
	_graphics(model, index, values, freestyle)


static func _tint(model: Node3D, values: Dictionary) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# Each authored panel has one surface. Keep its finish on the instance,
		# with the same lifetime as the rotor and motor finishes.
		if mi.mesh != null and mi.mesh.get_surface_count() == 1 and mi.material_override == null:
			var finish := mi.get_surface_override_material(0)
			if finish != null:
				mi.material_override = finish
				mi.set_surface_override_material(0, null)
		var part := _part(mi.name)
		if part.is_empty() or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var key: String = values[part]
		if key == mi.get_meta("paint_key", "stock"):
			continue
		# Only touch instance materials. Shared GLB surfaces must stay identical
		# across the hangar, main menu and subsequent flights.
		var body := part == "body"
		var source := mi.material_override
		if source == null:
			continue
		var first := not mi.has_meta("paint_original")
		if first:
			mi.set_meta("paint_original", source)
		var original: Material = mi.get_meta("paint_original")
		var painted := original
		if key != "stock":
			var color: Color = COLORS[key]
			painted = original.duplicate() as Material if first else source
			if painted is ShaderMaterial:
				painted.set_shader_parameter("prop_color", color)
				painted.set_shader_parameter("tip_color", color.lightened(0.45))
			elif painted is StandardMaterial3D:
				if mi.name.ends_with("_carbon"):
					color = color.darkened(0.52)
				elif mi.name.ends_with("_tips"):
					color = color.lightened(0.42)
				elif mi.name.ends_with("_vents"):
					color = color.darkened(0.56)
				# Leave headroom for the studio key light and outdoor sun.
				painted.albedo_color = color.darkened(0.36 if part != "motors" else 0.20)
				if part != "props":
					var metal := key in ["gold", "copper"]
					painted.metallic = 0.56 if metal else original.metallic
					painted.roughness = 0.28 if metal else original.roughness
					if metal:
						painted.albedo_color = color.darkened(0.18)
				if body:
					# Authored pigment maps would multiply the chosen hue.
					painted.albedo_texture = null
					painted.vertex_color_use_as_albedo = false
					painted.metallic_specular = 0.24
				if body and painted.emission_enabled:
					painted.emission = color
		else:
			mi.remove_meta("paint_original")
		mi.set_meta("paint_key", key)
		mi.material_override = painted


# The compact mobile exports merge several panels under one material name.
static func _panel(label: String, index: int) -> bool:
	match index:
		0: return label.ends_with("_carbon_0") or label == "Object_Material_003_0"
		1: return label in ["Object_3", "Object_5", "Object_6", "Object_7"]
		2, 5: return label.begins_with("frame_") or label.begins_with("styazka")
		3: return label in ["Object_86", "Object_59", "Object_32", "Object_5", "Object_113", "Object_115", "Object_521"]
		4: return label == "pisun_fuselage"
		6, 14, 15: return label.begins_with("Frame_") or label.begins_with("Duct_") or label.begins_with("Arm_")
		7, 8, 9: return label.begins_with("MobileMerged_Composite_") or label.ends_with("_Wing") or label.ends_with("_Fuselage") or label.ends_with("_Body") or label.ends_with("_Spine")
		13: return label.begins_with("Wing_") or label.begins_with("Spine_") or label == "Tailplane"
	return _part(label) == "body"


static func _badge_travel(index: int) -> Vector2:
	match index:
		4: return Vector2(0.06, 0.34)
		6: return Vector2(0.07, 0.10)
		7, 8, 9, 13: return Vector2(0.41, 0.22)
		10, 11, 12: return Vector2(0.075, 0.13)
		14, 15: return Vector2(0.08, 0.08)
	return Vector2(0.065, 0.14)


static func position_sticker(model: Node3D, index: int, values: Dictionary) -> void:
	var size: float = BADGE_SIZES[index] if index >= 0 and index < BADGE_SIZES.size() else 0.17
	var offset := Vector2(values.offset_x, values.offset_y) * _badge_travel(index) / 100.0
	if index == 0:
		offset.y += 0.04
	for mesh in model.get_meta("hull_panels", {}):
		if not is_instance_valid(mesh):
			continue
		var mat := mesh.material_overlay as ShaderMaterial
		if mat and mat.shader == GRAPHICS:
			mat.set_shader_parameter("diameter", size * values.scale_pct / 100.0)
			mat.set_shader_parameter("badge_offset", offset)


static func _graphics(model: Node3D, index: int, values: Dictionary, freestyle: bool) -> void:
	var repaint: bool = not freestyle and values.body != "stock"
	var motif := PATTERNS.find(values.pattern)
	var badge := STICKERS.find(values.sticker)
	var active := repaint or motif > 0 or badge > 0
	if not active and not model.has_meta("hull_panels"):
		return
	# Freeze the original model space before the showroom rescales and rotates it.
	if not model.has_meta("hull_panels"):
		var panels := {}
		var bounds := AABB()
		var root: Transform3D = model.get_meta("catalog_local_xf", model.transform)
		var to_hull := root * model.global_transform.affine_inverse()
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null or not _panel(mesh.name, index):
				continue
			var xf := to_hull * mesh.global_transform
			var box := xf * mesh.get_aabb()
			bounds = box if panels.is_empty() else bounds.merge(box)
			panels[mesh] = xf
		var span := maxf(0.00001, maxf(bounds.size.x, bounds.size.z))
		var normalize := Transform3D(Basis.IDENTITY, -bounds.get_center()).scaled(Vector3.ONE / span)
		# Project the badge across the top cover even when it sits above the frame.
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh in panels or not mesh.mesh or mesh.material_overlay or _part(mesh.name) in ["props", "motors"]:
				continue
			var xf := to_hull * mesh.global_transform
			var box := normalize * xf * mesh.get_aabb()
			var cover := mesh.name.begins_with("Battery_Stencil") or mesh.name.begins_with("Battery_Label")
			if index == 6:
				cover = cover or mesh.name.begins_with("Battery_Cell") or mesh.name.begins_with("Battery_Lid")
			var center := AABB(Vector3(-0.06, -0.5, -0.06), Vector3(0.12, 1, 0.12))
			if cover or (box.size.x > 0.055 and box.size.z > 0.055 and box.intersects(center)):
				panels[mesh] = xf
		for mesh in panels:
			panels[mesh] = normalize * panels[mesh]
		model.set_meta("hull_panels", panels)
	var panels: Dictionary = model.get_meta("hull_panels")
	for mesh in panels:
		if not is_instance_valid(mesh):
			continue
		var hull := _panel(mesh.name, index)
		var mat := mesh.material_overlay as ShaderMaterial
		if not active or (not hull and badge == 0):
			if mat and mat.shader == GRAPHICS:
				mesh.material_overlay = null
			continue
		if not mat or mat.shader != GRAPHICS:
			mat = ShaderMaterial.new()
			mat.shader = GRAPHICS
			mat.set_shader_parameter("hull_space", panels[mesh])
			mesh.material_overlay = mat
		mat.set_shader_parameter("custom_ink", values.pattern_color != "stock")
		mat.set_shader_parameter("ink_color", COLORS[values.pattern_color])
		mat.set_shader_parameter("vertical", index == 4)
		mat.set_shader_parameter("paired", index == 6)
		mat.set_shader_parameter("pigment", COLORS[values.body])
		mat.set_shader_parameter("accent", ACCENTS[values.body])
		mat.set_shader_parameter("metal_finish", values.body in ["gold", "copper"])
		mat.set_shader_parameter("wrap_map", Art.texture(values.pattern) if hull and motif > 0 else null)
		mat.set_shader_parameter("decal_map", Art.texture(values.sticker) if badge > 0 else null)
		mat.set_shader_parameter("repaint", repaint and hull)
		mat.set_shader_parameter("motif", motif if hull else 0)
		mat.set_shader_parameter("badge", badge)
	if active:
		position_sticker(model, index, values)
