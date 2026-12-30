## DronePropellerSystem: Animates rotating native propellers for every drone preset.
## Every drone uses its authentic, built-in propeller geometry separated at motor hubs.
class_name DronePropellerSystem
extends RefCounted

## Per-airframe propeller profiles.  `tools/blender_drone_parts.py` exports
## twelve unique meshes (`prop_p0..prop_p11`): 2/3/4 blades with different
## chord, pitch, sweep, thickness and hub.  Each preset uses its own mesh,
## scaled to the real `prop_d` and tinted per airframe.  The old stock props
## were one oversized white mesh shared by every drone.
const PROP_TINTS := [
	Color(0.07, 0.09, 0.09), # 0 Golka - black racing props
	Color(0.84, 0.86, 0.83), # 1 PinaPipe - white props
	Color(0.16, 0.18, 0.20), # 2 DJI Avata 2 - graphite
	Color(0.18, 0.25, 0.16), # 3 Sokil VTOL - olive
	Color(0.08, 0.09, 0.08), # 4 Peleng - black
	Color(0.17, 0.18, 0.20), # 5 Grim-7 - gunmetal
	Color(0.17, 0.18, 0.20), # 6 Grim-7M - gunmetal
	Color(0.68, 0.19, 0.02), # 7 Strila-8 - deep orange
	Color(0.08, 0.10, 0.15), # 8 Falcon-X - dark blue
	Color(0.10, 0.48, 0.24), # 9 Quad-5 - green
	Color(0.25, 0.30, 0.32), # 10 Magura - no props
	Color(0.22, 0.24, 0.16), # 11 military - olive
	Color(0.10, 0.12, 0.09), # 12 Baba Yaga - dark olive composite
	Color(0.72, 0.74, 0.72), # 13 Leleka - white composite
	Color(0.42, 0.45, 0.46), # 14 Furia - gray composite
	Color(0.10, 0.11, 0.12), # 15 Chaklun - graphite
]
const MOTOR_TINTS := [
	Color(0.12, 0.14, 0.16),
	Color(0.20, 0.22, 0.24),
	Color(0.20, 0.22, 0.24),
	Color(0.18, 0.22, 0.16),
	Color(0.12, 0.14, 0.14),
	Color(0.14, 0.15, 0.17),
	Color(0.14, 0.15, 0.17),
	Color(0.20, 0.16, 0.12),
	Color(0.12, 0.14, 0.18),
	Color(0.10, 0.18, 0.12),
	Color(0.20, 0.22, 0.24),
	Color(0.16, 0.18, 0.14),
	Color(0.12, 0.14, 0.11),
	Color(0.22, 0.23, 0.24),
	Color(0.20, 0.21, 0.22),
	Color(0.10, 0.11, 0.12),
]
const PARTS_PATH := "res://Assets/Drones/drone_parts.glb"
const PROP_BLUR_SHADER: Shader = preload("res://shaders/prop_blur_disc.gdshader")
## Must stay in sync with PROFILES in tools/blender_drone_parts.py.
const PROP_BLADES := [3, 3, 3, 2, 2, 3, 3, 3, 4, 4, 4, 3, 3, 2, 2, 4]
const PROP_INTACT := 0
const PROP_CHIPPED := 1
const PROP_BROKEN := 2
const FPV_BLUR_ON_RPM := 3000.0
const FPV_BLUR_OFF_RPM := 2400.0

static var _parts_ready := false
static var _props := {}          # preset index -> ArrayMesh
static var _fallback := {}       # blade count -> ArrayMesh
static var _motor_bell: ArrayMesh = null
static var _paint_cache: Dictionary = {}         # key -> immutable StandardMaterial3D
static var _prop_mat_cache: Dictionary = {}      # key -> immutable StandardMaterial3D
static var _double_sided_cache: Dictionary = {}  # key -> immutable StandardMaterial3D (bounded)
static var _double_sided_order: Array = []
static var _default_double_sided_mat: StandardMaterial3D = null
static var _blur_dim_cache: Dictionary = {}      # "preset_idx:pivot_name" -> Vector2(radius, disk_y)
static var _blur_template_cache: Dictionary = {} # "tint_hex:blades" -> shared resting ShaderMaterial


static func clear_caches() -> void:
	_paint_cache.clear()
	_prop_mat_cache.clear()
	_double_sided_cache.clear()
	_double_sided_order.clear()
	_default_double_sided_mat = null
	_blur_dim_cache.clear()
	_blur_template_cache.clear()
	_fpv_blur_tex_cache.clear()
	_prop_blur_plane_cache.clear()


## Sets up propeller pivots on the given drone model.
## Returns an Array of 4 Node3D pivots [FL, FR, BR, BL].
static func setup_propellers(model: Node3D, preset_index: int, prop_d: float = 5.0,
		blades: int = 3) -> Array[Node3D]:
	if model == null or not is_instance_valid(model):
		return []
	
	# Check if already set up and valid
	if model.has_meta("prop_pivots"):
		var existing = model.get_meta("prop_pivots")
		if existing is Array and existing.size() >= 1:
			var valid := true
			for p in existing:
				if p == null or not is_instance_valid(p):
					valid = false
					break
			if valid:
				var res: Array[Node3D] = []
				for p in existing:
					res.append(p as Node3D)
				return res

	var pivots: Array[Node3D] = []
	# Уманські фрістайл-дрони мають власні деталізовані гвинти з хрестиком —
	# не підміняємо їх загальними prop_pN з drone_parts.glb.
	var keep_native := bool(DroneCatalog.preset(preset_index).get("keep_native_props", false))
	var preserve_native_rotors := bool(DroneCatalog.preset(preset_index).get("preserve_native_rotor_materials", false))

	var p := DroneCatalog.preset(preset_index)

	# Fixed-wing pusher & jet-prop airframes: keep the authored rear propeller/spinner
	# geometry authored in Blender and spin around local +Z.
	if bool(p.get("pusher", false)) or bool(p.get("is_jet", false)):
		var pusher := model.find_child("propeller_rear", true, false) as Node3D
		if pusher != null:
			pusher.set_meta("spin_dir", 1.0)
			pusher.set_meta("spin_axis", Vector3(0.0, 0.0, 1.0))
			pusher.add_to_group("drone_prop_pivot")
			_ensure_double_sided_prop(pusher)
			_attach_fpv_blur_disk(pusher, prop_d, tint_from_p(p, preset_index), 0.0)
			pivots.append(pusher)
			if OS.has_environment("PROP_DEBUG"):
				print("[PROP-PUSHER] preset=", preset_index, " node=", pusher.name)
			model.set_meta("prop_pivots", pivots)
			model.set_meta("preset_index", preset_index)
			_assign_motor_slots(model, pivots)
			return pivots
		if OS.has_environment("PROP_DEBUG"):
			print("[PROP-PUSHER] MISSING preset=", preset_index,
					" props=", model.find_children("*prop*", "", true, false))
	# Fallback for legacy jet GLBs without `propeller_rear`: spin rear turbine rotor around +Z.
	if bool(p.get("is_jet", false)):
		var turbine := model.find_child("Chaklun_Turbine", true, false) as Node3D
		if turbine != null:
			turbine.set_meta("spin_dir", 1.0)
			turbine.set_meta("spin_axis", Vector3(0.0, 0.0, 1.0))
			turbine.add_to_group("drone_prop_pivot")
			_ensure_double_sided_prop(turbine)
			pivots.append(turbine)
		model.set_meta("prop_pivots", pivots)
		model.set_meta("preset_index", preset_index)
		_assign_motor_slots(model, pivots)
		return pivots

	# Baba Yaga: six native propellers authored as empties in the GLB. Keep
	# the detailed carbon blades & yellow/white tips instead of replacing them.
	if bool(p.get("heavy_bomber", false)):
		for i in range(6):
			var hex_prop := model.find_child("propeller_%d" % i, true, false) as Node3D
			if hex_prop == null:
				continue
			hex_prop.set_meta("spin_dir", 1.0 if i % 2 == 0 else -1.0)
			hex_prop.set_meta("spin_axis", Vector3.UP)
			hex_prop.add_to_group("drone_prop_pivot")
			_ensure_double_sided_prop(hex_prop)
			_attach_fpv_blur_disk(hex_prop, prop_d, tint_from_p(p, preset_index), 0.0)
			pivots.append(hex_prop)
		if pivots.size() == 6:
			model.set_meta("prop_pivots", pivots)
			model.set_meta("preset_index", preset_index)
			_assign_motor_slots(model, pivots)
			if OS.has_environment("PROP_DEBUG"):
				print("[PROP-HEX] Baba Yaga pivots=", pivots.size())
			return pivots
		pivots.clear()

	# Every quadcopter preset has parented motors and propellers:
	# motor_FL -> propeller_FL, motor_FR -> propeller_FR, motor_BR -> propeller_BR, motor_BL -> propeller_BL
	var corners := ["FL", "FR", "BR", "BL"]
	for i in range(corners.size()):
		var c: String = corners[i]
		var motor_node: Node3D = model.find_child("motor_" + c, true, false)
		var prop_node: Node3D = model.find_child("propeller_" + c, true, false)
		if OS.has_environment("PROP_DEBUG"):
			print("[PROP-NODE] ", c, " motor=", motor_node, " prop=", prop_node)
		
		# Pivot target is the motor (parent), which spins both motor bell and propeller child.
		# If motor node is absent, falls back to rotating propeller directly.
		var target_node: Node3D = motor_node if motor_node != null else prop_node
		if target_node != null:
			var dir: float = 1.0 if (i % 2 == 0) else -1.0
			target_node.set_meta("spin_dir", dir)
			# Spin around the pivot's local up axis.
			var axis: Vector3 = Vector3.UP
			target_node.set_meta("spin_axis", axis)
			target_node.add_to_group("drone_prop_pivot")
			pivots.append(target_node)
			
		var spin_rot := Vector3.ZERO
		var eff_prop_d := prop_d
		if target_node != null:
			var mp := _node_pos_in_model_parent(target_node, model)
			if absf(mp.x) > 0.04:
				var max_safe_d := absf(mp.x) * 2.0 * 0.78
				var base_vis_d := prop_d * 0.0254 * 0.72
				if base_vis_d > max_safe_d:
					eff_prop_d = max_safe_d / (0.0254 * 0.72)
		if prop_node != null:
			spin_rot = _flat_rotation(prop_node)
			if keep_native:
				if preserve_native_rotors:
					_ensure_double_sided_prop(prop_node)
				else:
					# Рідні гвинти вже в метрах/Y-up — лише легка нормалізація розміру.
					_normalise_prop_size(prop_node, eff_prop_d)
					_apply_prop_tint(prop_node, preset_index)
			elif _parts_available():
				_replace_prop(prop_node, preset_index, eff_prop_d, blades, spin_rot)
			else:
				_normalise_prop_size(prop_node, eff_prop_d)
				_apply_prop_tint(prop_node, preset_index)
		if motor_node != null:
			if keep_native:
				if not preserve_native_rotors:
					_apply_motor_tint(motor_node, prop_node, preset_index)
			elif _parts_available():
				_replace_motor(motor_node, prop_node, preset_index, spin_rot)
			else:
				_apply_motor_tint(motor_node, prop_node, preset_index)
		if target_node != null and prop_node != null:
			if prop_node.get_parent() == motor_node:
				# Preserve the authored axial clearance, remove radial export offsets.
				prop_node.position = Vector3.UP * prop_node.position.y
			_attach_fpv_blur_disk(target_node, eff_prop_d, tint_from_p(p, preset_index), prop_node.position.y)

	# Fallback for authored GLBs that export individual blades instead of
	# motor_FL / propeller_FL empties (the enemy-drone pack uses
	# Prop_00_Blade_*, Fan_Prop_* and Front/RearProp_*).  Group the blades of
	# each rotor under a generated pivot so the standard RPM animation works.
	if pivots.size() < 4 and bool(p.get("native_blade_pivots", false)):
		_setup_blade_pivots(model, pivots)
		for pv in pivots:
			_attach_fpv_blur_disk(pv, prop_d, tint_from_p(p, preset_index), 0.0)
	_align_resting_front_props(model, pivots, preset_index)
	model.set_meta("prop_pivots", pivots)
	model.set_meta("preset_index", preset_index)
	_assign_motor_slots(model, pivots)
	if OS.has_environment("PROP_DEBUG"):
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name).to_lower()
			if n.contains("prop") or n.contains("motor"):
				print("[PROP] ", mi.get_path(), " aabb=", mi.get_aabb().size,
						" scale=", mi.global_transform.basis.get_scale(),
						" mat=", mi.material_override)
	return pivots


static func _native_rotor_prefix(node_name: String) -> String:
	if not (node_name.begins_with("Prop_") or node_name.begins_with("Fan_Prop_")
			or node_name.begins_with("FrontProp_") or node_name.begins_with("RearProp_")):
		return ""
	for token in ["_Blade_", "_Tip_", "_Stripe_", "_HubScrew_", "_RootFairing_"]:
		var idx := node_name.find(token)
		if idx > 0:
			return node_name.substr(0, idx + 1)
	for suffix in ["_HubUpper", "_HubLower", "_Nut"]:
		if node_name.ends_with(suffix):
			return node_name.substr(0, node_name.length() - suffix.length() + 1)
	return ""


## Groups exported per-rotor meshes (blades, tips, stripes, hubs, nuts, fairings)
## under one pivot placed on the *_HubUpper shaft center so rotating the pivot
## spins the entire rotor cleanly around its motor hub instead of (0, 0, 0).
static func _setup_blade_pivots(model: Node3D, pivots: Array[Node3D]) -> void:
	var groups: Dictionary = {}
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
			if not (c is MeshInstance3D):
				continue
			var n := String(c.name)
			var prefix := _native_rotor_prefix(n)
			if prefix.is_empty():
				continue
			var p := c.get_parent()
			if p == null:
				continue
			var key := "%d:%s" % [p.get_instance_id(), prefix]
			if not groups.has(key):
				groups[key] = {"parent": p, "prefix": prefix, "parts": [], "hub": null}
			var g: Dictionary = groups[key]
			(g["parts"] as Array).append(c)
			if n.ends_with("_HubUpper"):
				g["hub"] = c
	var keys := groups.keys()
	keys.sort()
	for key in keys:
		var g: Dictionary = groups[key]
		var parent := g["parent"] as Node
		var parts: Array = g["parts"]
		if parent == null or parts.is_empty():
			continue
		var hub_node := g["hub"] as MeshInstance3D
		var hub_origin := Vector3.ZERO
		if hub_node != null:
			hub_origin = hub_node.transform * hub_node.get_aabb().get_center()
			hub_origin.y = hub_node.position.y
		else:
			var sum := Vector3.ZERO
			for part in parts:
				var mi := part as MeshInstance3D
				sum += mi.transform * mi.get_aabb().get_center()
			hub_origin = sum / float(parts.size())
		var pivot := Node3D.new()
		var clean_prefix := String(g["prefix"]).trim_suffix("_").replace("-", "_")
		pivot.name = "NativeProp_%s" % clean_prefix
		pivot.transform = Transform3D(Basis.IDENTITY, hub_origin)
		parent.add_child(pivot)
		for part in parts:
			var nd := part as Node3D
			var xf := nd.transform
			parent.remove_child(nd)
			nd.owner = null  # injected pivot is runtime-only, not a scene owner
			pivot.add_child(nd)
			nd.transform = Transform3D(xf.basis, xf.origin - hub_origin)
		pivot.set_meta("spin_dir", 1.0 if pivots.size() % 2 == 0 else -1.0)
		pivot.set_meta("spin_axis", Vector3.UP)
		pivot.add_to_group("drone_prop_pivot")
		_ensure_double_sided_prop(pivot)
		pivots.append(pivot)
	if OS.has_environment("PROP_DEBUG"):
		print("[PROP-NATIVE] generated pivots=", pivots.size(), " groups=", keys)


## Real props turn at 15-25k RPM, which aliases into a frozen or strobing disc
## on a 60 Hz display.  The visual layer therefore drives the pivots at a
## readable rate while the flight model keeps the physical RPM: the blades stay
## clearly in motion instead of appearing stopped.
## Below 4 revolutions/second so three blades stay distinguishable at
## 24 recorded frames/second and 30 Hz on lower-power phones.
const MAX_VISUAL_RPM := 218.0

## Spins all 4 propellers by delta according to motor RPM.
## If rpms is empty, an idle spin is applied (useful for menus & preview).
static func animate_propellers(model: Node3D, delta: float, rpms: Array = []) -> void:
	if model == null or not is_instance_valid(model):
		return
	var pivots = model.get_meta("prop_pivots", null)
	if pivots == null or not (pivots is Array) or pivots.is_empty():
		var preset_idx: int = int(model.get_meta("preset_index", 0))
		pivots = setup_propellers(model, preset_idx)
	if pivots == null or pivots.is_empty():
		return

	var has_rpms := not rpms.is_empty()
	for i in range(pivots.size()):
		var pivot: Node3D = pivots[i]
		if pivot == null or not is_instance_valid(pivot):
			continue
		var dmg_state := int(pivot.get_meta("prop_damage_state", PROP_INTACT))
		if dmg_state >= PROP_BROKEN:
			continue
		var rpm: float = 240.0 # Menu idle spin (4 rev/s - smooth, visible rotation without wagon-wheel aliasing)
		if has_rpms and not rpms.is_empty():
			var slot_idx := int(pivot.get_meta("motor_slot", i % rpms.size()))
			rpm = float(rpms[slot_idx % rpms.size()])
		if dmg_state == PROP_CHIPPED:
			rpm *= 0.72
		var dir: float = float(pivot.get_meta("spin_dir", 1.0))
		# Preserve direction and the zero-RPM stop, but squeeze the enormous
		# physical RPM into a range the eye can actually resolve.
		var visual_rpm := rpm
		if has_rpms:
			var speed := absf(rpm)
			visual_rpm = signf(rpm) * minf(speed, lerpf(102.0, MAX_VISUAL_RPM, clampf(speed / 11000.0, 0.0, 1.0)))
		var rad_step: float = visual_rpm * (TAU / 60.0) * delta * dir
		var axis: Vector3 = pivot.get_meta("spin_axis", Vector3.UP)
		pivot.rotate_object_local(axis, rad_step)


## Normalises the native propeller diameter to the preset's real prop_d
## (inches -> metres).  The Blender mesh is kept, so the mount and blade shape
## stay authentic; only the scale is corrected.
static func _parts_available() -> bool:
	_ensure_parts()
	return not _props.is_empty()


static func _ensure_parts() -> void:
	if _parts_ready:
		return
	_parts_ready = true
	if not ResourceLoader.exists(PARTS_PATH):
		return
	var packed := load(PARTS_PATH) as PackedScene
	if packed == null:
		return
	var scene := packed.instantiate()
	for index in range(PROP_BLADES.size()):
		var mi := scene.find_child("prop_p%d" % index, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mesh := _copy_mesh(mi.mesh)
		_props[index] = mesh
		var blade_key: int = PROP_BLADES[index]
		if not _fallback.has(blade_key):
			_fallback[blade_key] = mesh
	var bell := scene.find_child("motor_bell", true, false) as MeshInstance3D
	if bell != null and bell.mesh != null:
		_motor_bell = _copy_mesh(bell.mesh)
	scene.free()


static func _copy_mesh(src: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	if src == null:
		return out
	for s in range(src.get_surface_count()):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(s))
	return out


## New prop meshes are authored in Blender at exactly 1.0 m diameter, with the
## blades in the XZ plane and the spin axis on +Y.  The native mount rotation is
## preserved by aligning +Y with the stock prop's flat axis.
static func _flat_rotation(prop_node: Node3D) -> Vector3:
	if prop_node == null or not prop_node.is_inside_tree():
		# Tests and the menu may inspect a model before it is parented; asking
		# for a global transform there spams errors and returns identity anyway.
		return Vector3.ZERO
	var box := AABB()
	var first := true
	for mi in _prop_meshes(prop_node):
		var xf := prop_node.global_transform.affine_inverse() * mi.global_transform
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return Vector3.ZERO
	var dims := [box.size.x, box.size.y, box.size.z]
	var smallest := 0
	for i in range(1, 3):
		if dims[i] < dims[smallest]:
			smallest = i
	match smallest:
		0:
			return Vector3(0.0, 0.0, -PI * 0.5)
		2:
			return Vector3(PI * 0.5, 0.0, 0.0)
		_:
			return Vector3.ZERO


static func _profile_index_for(p: Dictionary, preset_index: int) -> int:
	return clampi(int(p.get("parts_profile", preset_index)), 0, PROP_BLADES.size() - 1)


static func _replace_prop(prop_node: Node3D, preset_index: int, prop_d: float,
		blades: int, spin_rot: Vector3) -> void:
	if prop_node.has_meta("new_prop"):
		return
	prop_node.set_meta("new_prop", true)
	var p := DroneCatalog.preset(preset_index)
	var idx := _profile_index_for(p, preset_index)
	var wanted := clampi(blades, 2, 4)
	var mesh: ArrayMesh = null
	# A preset profile is authoritative only when its blade count matches the
	# flight model.  Custom builder airframes fall back to a generic profile.
	if _props.has(idx) and int(PROP_BLADES[idx]) == wanted:
		mesh = _props[idx]
	if mesh == null:
		mesh = _fallback.get(wanted)
	if mesh == null:
		mesh = _props.get(0)
	if mesh == null:
		return
	_strip_meshes(prop_node)
	var mi := MeshInstance3D.new()
	mi.name = "NewPropMesh"
	mi.mesh = mesh
	mi.rotation = spin_rot
	# The models are stylised and read visually larger than a scale drawing;
	# 0.72 keeps the real prop_d class while stopping the blades from swallowing
	# the airframe in the hangar / chase view.
	mi.scale = Vector3.ONE * maxf(prop_d * 0.0254 * 0.72, 0.02)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint: Color = p.get("prop_tint", PROP_TINTS[idx % PROP_TINTS.size()])
	mi.material_override = _prop_material(tint)
	prop_node.add_child(mi)


static func _replace_motor(motor_node: Node3D, prop_node: Node3D,
		preset_index: int, spin_rot: Vector3) -> void:
	if motor_node.has_meta("new_motor") or _motor_bell == null:
		return
	motor_node.set_meta("new_motor", true)
	_strip_meshes_except(motor_node, prop_node)
	var p := DroneCatalog.preset(preset_index)
	var idx := _profile_index_for(p, preset_index)
	var stator_mm := float(int(p.get("motor_size", 2207)) / 100)
	if stator_mm < 5.0:
		stator_mm = 22.0
	var bell_d := stator_mm * 0.001 * 1.30
	var mi := MeshInstance3D.new()
	mi.name = "NewMotorBell"
	mi.mesh = _motor_bell
	mi.rotation = spin_rot
	mi.scale = Vector3.ONE * bell_d
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint: Color = p.get("motor_tint", MOTOR_TINTS[idx % MOTOR_TINTS.size()])
	mi.material_override = _paint(tint, 0.42, 0.62)
	motor_node.add_child(mi)


static func _strip_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).mesh = null
	for child in node.get_children():
		_strip_meshes(child)


static func _strip_meshes_except(node: Node, skip: Node) -> void:
	if node == skip:
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).mesh = null
	for child in node.get_children():
		_strip_meshes_except(child, skip)


static func _paint(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var key := "%s:%.3f:%.3f" % [color.to_html(true), roughness, metallic]
	if _paint_cache.has(key):
		return _paint_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_paint_cache[key] = mat
	return mat


## Blades are thin twisted airfoils authored from open-ended sections.  A stock
## single-sided material made them vanish whenever the back face turned toward
## the camera (hangar turntable, chase cam), which read as "static/invisible"
## propellers.  Double-sided shading plus a rim term keeps every blade readable
## from any angle while preserving the per-airframe tint.
static func _prop_material(tint: Color) -> StandardMaterial3D:
	var key := tint.to_html(true)
	if _prop_mat_cache.has(key):
		return _prop_mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Very dark carbon/gunmetal tints disappear against the hangar backdrop.
	# Lift them to a readable floor without changing the airframe identity.
	var lum := tint.get_luminance()
	if lum < 0.24:
		tint = tint.lightened((0.24 - lum) * 1.35)
	mat.albedo_color = tint
	mat.roughness = 0.38
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.45
	mat.rim_tint = 0.7
	_prop_mat_cache[key] = mat
	return mat


static func _ensure_double_sided_prop(node: Node) -> void:
	if node == null:
		return
	for mi in _prop_meshes(node):
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D:
				var sm := src as StandardMaterial3D
				if sm.cull_mode != BaseMaterial3D.CULL_DISABLED:
					var sid := sm.get_instance_id()
					var dup := _double_sided_cache.get(sid, null) as StandardMaterial3D
					if dup == null:
						dup = sm.duplicate() as StandardMaterial3D
						dup.cull_mode = BaseMaterial3D.CULL_DISABLED
						_double_sided_cache[sid] = dup
						_double_sided_order.append(sid)
						while _double_sided_order.size() > 32:
							_double_sided_cache.erase(_double_sided_order.pop_front())
					mi.set_surface_override_material(s, dup)
			elif src == null:
				if _default_double_sided_mat == null:
					_default_double_sided_mat = StandardMaterial3D.new()
					_default_double_sided_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(s, _default_double_sided_mat)


static func _normalise_prop_size(prop_node: Node3D, prop_d: float) -> void:
	if prop_node == null or prop_node.has_meta("prop_size_normalised"):
		return
	prop_node.set_meta("prop_size_normalised", true)
	var box := AABB()
	var first := true
	for mi in _prop_meshes(prop_node):
		# Прев'ю-моделі можуть ще не бути в дереві — global_transform тоді
		# повертає матрицю за замовчуванням і Godot друкує помилку.
		var xf: Transform3D
		if prop_node.is_inside_tree() and mi.is_inside_tree():
			xf = prop_node.global_transform.affine_inverse() * mi.global_transform
		else:
			xf = prop_node.transform.affine_inverse() * mi.transform
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return
	var dims := [box.size.x, box.size.y, box.size.z]
	dims.sort()
	var diameter: float = dims[2]
	var target: float = prop_d * 0.0254 * 0.72
	if diameter > 0.0001 and target > 0.0001:
		var factor := clampf(target / diameter, 0.10, 3.0)
		prop_node.scale *= factor


static func _prop_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		out.append_array(_prop_meshes(child))
	return out


static func _apply_prop_tint(node: Node, preset_index: int) -> void:
	var p := DroneCatalog.preset(preset_index)
	var idx := _profile_index_for(p, preset_index)
	var tint: Color = p.get("prop_tint", PROP_TINTS[idx % PROP_TINTS.size()])
	var mat := _prop_material(tint)
	_apply_material_recursive(node, mat)
	if OS.has_environment("PROP_DEBUG"):
		for mi in _prop_meshes(node):
			print("[PROP-TINT] ", mi.name, " override=", mi.material_override,
					" surfaces=", mi.mesh.get_surface_count() if mi.mesh != null else -1)


static func _apply_motor_tint(motor: Node, prop: Node, preset_index: int) -> void:
	var p := DroneCatalog.preset(preset_index)
	var idx := _profile_index_for(p, preset_index)
	var tint: Color = p.get("motor_tint", MOTOR_TINTS[idx % MOTOR_TINTS.size()])
	_apply_material_skip(motor, prop, _paint(tint, 0.42, 0.62))


static func _apply_material_skip(node: Node, skip: Node, mat: Material) -> void:
	if node == skip:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mi.material_override = mat
	for child in node.get_children():
		_apply_material_skip(child, skip, mat)


static func _apply_body_matching_prop_material(node: Node, preset_index: int) -> void:
	if node == null:
		return
	
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.22
	mat.metallic = 0.15
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.4
	mat.clearcoat_roughness = 0.2
	
	var p := DroneCatalog.preset(preset_index)
	mat.albedo_color = p.get("body_prop_tint", Color(0.22, 0.22, 0.22))

	_apply_material_recursive(node, mat)


static func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			# Force the per-airframe tint.  The native props ship with a white
			# texture; keeping that texture was why every drone had white props.
			mi.material_override = mat
	for child in node.get_children():
		_apply_material_recursive(child, mat)


static func tint_from_p(p: Dictionary, preset_index: int) -> Color:
	var idx := _profile_index_for(p, preset_index)
	return p.get("prop_tint", PROP_TINTS[idx % PROP_TINTS.size()])


static var _fpv_blur_tex_cache: Dictionary = {}
static var _prop_blur_plane_cache: Dictionary = {}


static func _get_fpv_blur_texture(tint: Color) -> GradientTexture2D:
	var key := "%02x%02x%02x" % [int(clampf(tint.r, 0.0, 1.0) * 255.0),
			int(clampf(tint.g, 0.0, 1.0) * 255.0), int(clampf(tint.b, 0.0, 1.0) * 255.0)]
	if _fpv_blur_tex_cache.has(key):
		return _fpv_blur_tex_cache[key] as GradientTexture2D
	var col := tint.lightened(0.28)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.20, 0.58, 0.84, 0.95, 1.0])
	grad.colors = PackedColorArray([
		Color(0.10, 0.11, 0.12, 0.12),
		Color(0.14, 0.15, 0.17, 0.36),
		Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.46),
		Color(col.r, col.g, col.b, 0.82),
		Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, 0.48),
		Color(col.r, col.g, col.b, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = grad
	_fpv_blur_tex_cache[key] = tex
	return tex


static func _measure_pivot_blade_radius_and_y(pivot: Node3D, fallback_r: float, fallback_y: float) -> Vector2:
	var max_r := 0.0
	var pts: Array[Vector2] = [] # (r, y) samples from actual blade vertices or AABB
	var stack: Array = [[pivot, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur := pair[0] as Node
		var xform := pair[1] as Transform3D
		for ch in cur.get_children():
			var ch_xform := xform * (ch as Node3D).transform if ch is Node3D else xform
			stack.append([ch, ch_xform])
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh == null or mi.get_meta("workshop_replaced_hidden", false):
				continue
			if cur != pivot and not _is_blade_mesh(mi, pivot):
				continue
			var used_verts := false
			for si in range(mi.mesh.get_surface_count()):
				var arrs := mi.mesh.surface_get_arrays(si)
				if arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
					var step := maxi(1, int(verts.size() / 96))
					for vi in range(0, verts.size(), step):
						var pt := xform * verts[vi]
						var rr := sqrt(pt.x * pt.x + pt.z * pt.z)
						if rr > max_r:
							max_r = rr
						pts.append(Vector2(rr, pt.y))
					used_verts = true
			if not used_verts:
				var aabb := mi.mesh.get_aabb()
				for ci in range(8):
					var pt := xform * aabb.get_endpoint(ci)
					var rr := sqrt(pt.x * pt.x + pt.z * pt.z)
					if rr > max_r:
						max_r = rr
					pts.append(Vector2(rr, pt.y))
	var out_r := max_r if max_r > 0.012 else fallback_r
	var y_sum := 0.0
	var y_cnt := 0
	var min_tip_r := out_r * 0.55
	for p in pts:
		if p.x >= min_tip_r:
			y_sum += p.y
			y_cnt += 1
	if y_cnt == 0 and not pts.is_empty():
		for p in pts:
			y_sum += p.y
			y_cnt += 1
	var max_y := -1e9
	for p in pts:
		if p.x >= min_tip_r and p.y > max_y:
			max_y = p.y
	var avg_y := (y_sum / float(y_cnt)) if y_cnt > 0 else fallback_y
	var out_y := lerpf(avg_y, max_y, 0.40) if (y_cnt > 0 and max_y > -1e8) else avg_y
	return Vector2(out_r, out_y)


static func _get_prop_blur_plane(radius: float) -> PlaneMesh:
	var key := "%.3f" % radius
	if _prop_blur_plane_cache.has(key):
		return _prop_blur_plane_cache[key] as PlaneMesh
	var pm := PlaneMesh.new()
	var d := radius * 2.02
	pm.size = Vector2(d, d)
	_prop_blur_plane_cache[key] = pm
	return pm


static func _attach_fpv_blur_disk(pivot: Node3D, prop_d: float, tint: Color, y_off: float = 0.0) -> void:
	if pivot == null or not is_instance_valid(pivot):
		return
	if pivot.get_node_or_null("FpvPropBlurDisk") != null:
		return
	var fallback_r := maxf(prop_d * 0.0254 * 0.36, 0.03)
	var spin_axis: Vector3 = pivot.get_meta("spin_axis", Vector3.UP)
	var is_pusher_axis := absf(spin_axis.z) > 0.7
	var preset_idx := -1
	var blade_cnt := 3.0
	var model_cur: Node = pivot.get_parent()
	while model_cur != null:
		if model_cur.has_meta("preset_index"):
			preset_idx = int(model_cur.get_meta("preset_index", -1))
			var p_dict := DroneCatalog.preset(preset_idx)
			var prof_i := _profile_index_for(p_dict, preset_idx)
			blade_cnt = float(clampi(int(p_dict.get("blades", PROP_BLADES[prof_i])), 2, 4))
			break
		model_cur = model_cur.get_parent()

	var dim_key := "%d:%s:%.3f:%.3f:%d" % [preset_idx, String(pivot.name), prop_d, y_off, 1 if is_pusher_axis else 0]
	var radius := fallback_r
	var disk_y := y_off
	if preset_idx >= 0 and _blur_dim_cache.has(dim_key):
		var cached_dim: Vector2 = _blur_dim_cache[dim_key]
		radius = cached_dim.x
		disk_y = cached_dim.y
	else:
		if is_pusher_axis:
			var max_xy := 0.0
			var p_stack: Array = [[pivot, Transform3D.IDENTITY]]
			while not p_stack.is_empty():
				var pair: Array = p_stack.pop_back()
				var cur := pair[0] as Node
				var xf := pair[1] as Transform3D
				for ch in cur.get_children():
					var ch_xf := xf * (ch as Node3D).transform if ch is Node3D else xf
					p_stack.append([ch, ch_xf])
				if cur is MeshInstance3D:
					var mi := cur as MeshInstance3D
					if mi.mesh != null and _is_blade_mesh(mi, pivot):
						var aabb := mi.mesh.get_aabb()
						for ci in range(8):
							var pt := xf * aabb.get_endpoint(ci)
							max_xy = maxf(max_xy, sqrt(pt.x * pt.x + pt.y * pt.y))
			if max_xy > 0.03:
				radius = max_xy
		else:
			var measured := _measure_pivot_blade_radius_and_y(pivot, fallback_r, y_off)
			radius = maxf(measured.x, 0.03)
			disk_y = measured.y
		if preset_idx >= 0:
			_blur_dim_cache[dim_key] = Vector2(radius, disk_y)

	var disk := MeshInstance3D.new()
	disk.name = "FpvPropBlurDisk"
	disk.mesh = _get_prop_blur_plane(radius)
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disk.visible = false
	if is_pusher_axis:
		disk.position = Vector3.ZERO
		disk.rotation.x = PI * 0.5
	else:
		disk.position = Vector3(0.0, disk_y, 0.0)

	var body_tint := tint
	var lum := body_tint.get_luminance()
	if lum < 0.22:
		body_tint = body_tint.lightened((0.22 - lum) * 1.25)
	var tip_tint := body_tint.lightened(0.45)

	var tmpl_key := "%s:%d" % [body_tint.to_html(true), int(blade_cnt)]
	var smat := _blur_template_cache.get(tmpl_key, null) as ShaderMaterial
	if smat == null:
		smat = ShaderMaterial.new()
		smat.shader = PROP_BLUR_SHADER
		smat.set_shader_parameter("prop_color", body_tint)
		smat.set_shader_parameter("tip_color", tip_tint)
		smat.set_shader_parameter("blade_count", blade_cnt)
		smat.set_shader_parameter("rpm_norm", 0.0)
		smat.set_shader_parameter("spin_phase", 0.0)
		smat.set_shader_parameter("base_alpha", 0.38)
		smat.set_shader_parameter("chipped", 0.0)
		_blur_template_cache[tmpl_key] = smat
	disk.material_override = smat
	disk.set_meta("shared_blur_mat", true)
	pivot.add_child(disk)


static func _is_blade_mesh(mi: MeshInstance3D, pivot: Node3D) -> bool:
	if mi == null or mi.mesh == null or mi.get_meta("workshop_replaced_hidden", false):
		return false
	var nm := String(mi.name).to_lower()
	if nm == "fpvpropblurdisk" or nm == "newmotorbell" or nm.contains("motor"):
		return false
	if nm.contains("prop") or nm.contains("blade") or nm.contains("tip") \
			or nm.contains("stripe") or nm.contains("fairing"):
		return true
	var cur: Node = mi.get_parent()
	while cur != null and cur != pivot:
		var pn := String(cur.name).to_lower()
		if pn.contains("prop"):
			return true
		cur = cur.get_parent()
	return String(pivot.name).to_lower().begins_with("propeller_")


static func _set_pivot_blades_visible(pivot: Node3D, show_blades: bool) -> void:
	var stack: Array[Node] = [pivot]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and cur != pivot:
			var mi := cur as MeshInstance3D
			if mi.get_meta("workshop_replaced_hidden", false):
				mi.visible = false
				continue
			if _is_blade_mesh(mi, pivot):
				mi.visible = show_blades


static func update_fpv_prop_blur(model: Node3D, rpms: Array, is_fpv: bool,
		sun_dir: Vector3 = Vector3(0.45, 0.72, 0.52),
		sun_color: Color = Color(1.0, 0.95, 0.86),
		_delta: float = 0.016) -> void:
	if model == null or not is_instance_valid(model):
		return
	var sun_n := sun_dir.normalized() if sun_dir.length_squared() > 0.0001 else Vector3(0.45, 0.72, 0.52)
	var sun_v := Vector3(sun_color.r, sun_color.g, sun_color.b)
	var pivots = model.get_meta("prop_pivots", [])
	for idx in range(pivots.size()):
		var pv := pivots[idx] as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		var dmg_state := int(pv.get_meta("prop_damage_state", PROP_INTACT))
		var disk := pv.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D
		if dmg_state >= PROP_BROKEN or not pv.visible:
			if disk != null:
				disk.visible = false
			if dmg_state >= PROP_BROKEN:
				_set_pivot_blades_visible(pv, false)
			continue
		var slot := int(pv.get_meta("motor_slot", idx % maxi(rpms.size(), 1)))
		var rpm := 0.0
		if not rpms.is_empty():
			rpm = absf(float(rpms[slot % rpms.size()]))
		var smat := disk.material_override as ShaderMaterial if disk != null else null
		# In FPV the swept blades replace the opaque mesh. Separate thresholds
		# keep small RPM fluctuations from flashing sharp edges back into view.
		var threshold := 1200.0
		if is_fpv and disk != null:
			threshold = FPV_BLUR_OFF_RPM if disk.visible else FPV_BLUR_ON_RPM
		var show_disk := smat != null and rpm >= threshold
		_set_pivot_blades_visible(pv, not (is_fpv and show_disk))
		if disk != null:
			disk.visible = show_disk
		if not show_disk:
			continue
		if disk.get_meta("shared_blur_mat", false):
			smat = smat.duplicate() as ShaderMaterial
			disk.material_override = smat
			disk.set_meta("shared_blur_mat", false)
		var rpm_t := clampf((rpm - 1200.0) / 10000.0, 0.0, 1.0)
		smat.set_shader_parameter("rpm_norm", rpm_t)
		# The disc already rotates with its pivot. A second phase can cancel
		# that rotation or reverse it at the replay sampling rate.
		smat.set_shader_parameter("spin_phase", float(slot) * 1.37)
		smat.set_shader_parameter("sun_dir", sun_n)
		smat.set_shader_parameter("sun_color", sun_v)
		smat.set_shader_parameter("fpv_sweep", is_fpv)
		smat.set_shader_parameter("base_alpha", 0.40 if is_fpv else 0.42 * smoothstep(0.0, 0.35, rpm_t))
		smat.set_shader_parameter("chipped", 1.0 if dmg_state == PROP_CHIPPED else 0.0)


static func _align_resting_front_props(model: Node3D, pivots: Array[Node3D], preset_index: int) -> void:
	if model == null:
		return
	var p := DroneCatalog.preset(preset_index)
	if bool(p.get("heavy_bomber", false)) or bool(p.get("fixed_wing", false)) or bool(p.get("is_vtol", false)):
		return
	for pv in pivots:
		if pv == null or not is_instance_valid(pv) or pv.has_meta("resting_aligned"):
			continue
		var mp := _node_pos_in_model_parent(pv, model)
		if mp.z < -0.005 and absf(mp.x) > 0.03:
			pv.set_meta("resting_aligned", true)
			var axis: Vector3 = pv.get_meta("spin_axis", Vector3.UP)
			var rest_rad := deg_to_rad(28.0 if mp.x < 0.0 else -28.0)
			pv.rotate_object_local(axis, rest_rad)


static func _node_pos_in_model_parent(node: Node3D, model: Node3D) -> Vector3:
	var stop_node := model.get_parent() if model.get_parent() != null else model
	var pos := Vector3.ZERO
	var cur: Node = node
	while cur != null and cur != stop_node:
		if cur is Node3D:
			pos = (cur as Node3D).transform * pos
		cur = cur.get_parent()
	return pos


static func _assign_motor_slots(model: Node3D, pivots: Array[Node3D]) -> void:
	var use_spatial := model != null and absf(model.rotation.y) > 0.1 and pivots.size() > 1
	for i in range(pivots.size()):
		var pv := pivots[i]
		if pv == null or not is_instance_valid(pv):
			continue
		var nm := String(pv.name).to_lower()
		var slot := i % 4
		if use_spatial:
			var mp := _node_pos_in_model_parent(pv, model)
			var front := mp.z <= 0.0
			var left := mp.x <= 0.0
			if front and left:
				slot = 0
			elif front and not left:
				slot = 1
			elif not front and not left:
				slot = 2
			else:
				slot = 3
		elif nm.contains("_fl") or nm.ends_with("fl"):
			slot = 0
		elif nm.contains("_fr") or nm.ends_with("fr"):
			slot = 1
		elif nm.contains("_br") or nm.ends_with("br") or nm.contains("_rl"):
			if nm.contains("_br") or nm.ends_with("br"):
				slot = 2
			else:
				slot = 3
		elif nm.contains("_bl") or nm.ends_with("bl"):
			slot = 3
		elif pivots.size() > 1:
			var mp := _node_pos_in_model_parent(pv, model)
			var front := mp.z <= 0.0
			var left := mp.x <= 0.0
			if front and left:
				slot = 0
			elif front and not left:
				slot = 1
			elif not front and not left:
				slot = 2
			else:
				slot = 3
		pv.set_meta("motor_slot", slot)
		if not pv.has_meta("prop_damage_state"):
			pv.set_meta("prop_damage_state", PROP_INTACT)


static func _set_blades_deformed(pivot: Node3D, chipped: bool) -> void:
	var stack: Array[Node] = [pivot]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and cur != pivot:
			var mi := cur as MeshInstance3D
			if mi.get_meta("workshop_replaced_hidden", false):
				mi.visible = false
				continue
			if _is_blade_mesh(mi, pivot):
				if not mi.has_meta("_orig_blade_scale"):
					mi.set_meta("_orig_blade_scale", mi.scale)
					mi.set_meta("_orig_blade_rot", mi.rotation_degrees)
				var base_s: Vector3 = mi.get_meta("_orig_blade_scale")
				var base_r: Vector3 = mi.get_meta("_orig_blade_rot")
				if chipped:
					mi.scale = Vector3(base_s.x * 0.78, base_s.y, base_s.z * 0.62)
					mi.rotation_degrees = Vector3(base_r.x + 11.0, base_r.y, base_r.z + 9.0)
				else:
					mi.scale = base_s
					mi.rotation_degrees = base_r


static func set_motor_prop_state(model: Node3D, motor_idx: int, state: int) -> void:
	if model == null or not is_instance_valid(model):
		return
	var pivots = model.get_meta("prop_pivots", null)
	if not (pivots is Array):
		return
	for raw_pv in pivots:
		var pv := raw_pv as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		var slot := int(pv.get_meta("motor_slot", 0))
		if slot != motor_idx:
			continue
		pv.set_meta("prop_damage_state", state)
		var disk := pv.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D
		if state >= PROP_BROKEN:
			_set_pivot_blades_visible(pv, false)
			if disk != null:
				disk.visible = false
		elif state == PROP_CHIPPED:
			_set_pivot_blades_visible(pv, true)
			_set_blades_deformed(pv, true)
		else:
			_set_blades_deformed(pv, false)
			_set_pivot_blades_visible(pv, true)


static func reset_propeller_damage(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	var pivots = model.get_meta("prop_pivots", null)
	if not (pivots is Array):
		return
	for raw_pv in pivots:
		var pv := raw_pv as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		pv.set_meta("prop_damage_state", PROP_INTACT)
		_set_blades_deformed(pv, false)
		_set_pivot_blades_visible(pv, true)



