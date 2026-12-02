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
	Color(0.18, 0.25, 0.16), # 3 Pisun VTOL - olive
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
## Must stay in sync with PROFILES in tools/blender_drone_parts.py.
const PROP_BLADES := [3, 3, 3, 2, 2, 3, 3, 3, 4, 4, 4, 3, 3, 2, 2, 3]

static var _parts_ready := false
static var _props := {}          # preset index -> ArrayMesh
static var _fallback := {}       # blade count -> ArrayMesh
static var _motor_bell: ArrayMesh = null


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

	var p := DroneCatalog.preset(preset_index)

	# Fixed-wing pusher drones: keep the authored rear propeller/spinner geometry
	# authored in Blender and spin around local +Z.
	if bool(p.get("pusher", false)):
		var pusher := model.find_child("propeller_rear", true, false) as Node3D
		if pusher != null:
			pusher.set_meta("spin_dir", 1.0)
			pusher.set_meta("spin_axis", Vector3(0.0, 0.0, 1.0))
			pusher.add_to_group("drone_prop_pivot")
			_ensure_double_sided_prop(pusher)
			pivots.append(pusher)
			if OS.has_environment("PROP_DEBUG"):
				print("[PROP-PUSHER] preset=", preset_index, " node=", pusher.name)
			model.set_meta("prop_pivots", pivots)
			model.set_meta("preset_index", preset_index)
			return pivots
		if OS.has_environment("PROP_DEBUG"):
			print("[PROP-PUSHER] MISSING preset=", preset_index,
					" props=", model.find_children("*prop*", "", true, false))
	# Jet interceptor: spin the authored rear turbine rotor if present in the GLB.
	if bool(p.get("is_jet", false)):
		var turbine := model.find_child("Chaklun_Turbine", true, false) as Node3D
		if turbine != null:
			turbine.set_meta("spin_dir", 1.0)
			turbine.set_meta("spin_axis", Vector3.UP)
			turbine.add_to_group("drone_prop_pivot")
			_ensure_double_sided_prop(turbine)
			pivots.append(turbine)
		model.set_meta("prop_pivots", pivots)
		model.set_meta("preset_index", preset_index)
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
			pivots.append(hex_prop)
		if pivots.size() == 6:
			for hx in pivots:
				_attach_blur_disc(hx, hx, float(p.get("prop_d", 10.0)),
						p.get("prop_tint", PROP_TINTS[preset_index % PROP_TINTS.size()]), Vector3.ZERO)
			model.set_meta("prop_pivots", pivots)
			model.set_meta("preset_index", preset_index)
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
		if prop_node != null:
			spin_rot = _flat_rotation(prop_node)
			if keep_native:
				# Рідні гвинти вже в метрах/Y-up — лише легка нормалізація розміру.
				_normalise_prop_size(prop_node, prop_d)
				_apply_prop_tint(prop_node, preset_index)
			elif _parts_available():
				_replace_prop(prop_node, preset_index, prop_d, blades, spin_rot)
			else:
				_normalise_prop_size(prop_node, prop_d)
				_apply_prop_tint(prop_node, preset_index)
		if motor_node != null:
			if keep_native:
				_apply_motor_tint(motor_node, prop_node, preset_index)
			elif _parts_available():
				_replace_motor(motor_node, prop_node, preset_index, spin_rot)
			else:
				_apply_motor_tint(motor_node, prop_node, preset_index)
		if target_node != null:
			var p_idx := _profile_index_for(p, preset_index)
			var tint: Color = p.get("prop_tint", PROP_TINTS[p_idx % PROP_TINTS.size()])
			var blur_host: Node3D = prop_node if (prop_node != null and prop_node != target_node and target_node.is_ancestor_of(prop_node)) else null
			_attach_blur_disc(target_node, blur_host, prop_d, tint, spin_rot)

	# Fallback for authored GLBs that export individual blades instead of
	# motor_FL / propeller_FL empties (the enemy-drone pack uses
	# Prop_00_Blade_*, Fan_Prop_* and Front/RearProp_*).  Group the blades of
	# each rotor under a generated pivot so the standard RPM animation works.
	if pivots.size() < 4 and bool(p.get("native_blade_pivots", false)):
		_setup_blade_pivots(model, pivots)
	model.set_meta("prop_pivots", pivots)
	model.set_meta("preset_index", preset_index)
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
## under one pivot placed at *_HubUpper.transform.origin so rotating the pivot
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
		var hub_node := g["hub"] as Node3D
		var hub_origin := Vector3.ZERO
		if hub_node != null:
			hub_origin = hub_node.transform.origin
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
const MAX_VISUAL_RPM := 1010.0

## Blades and the motion disc never read as two props at once.  Below the first
## threshold the authored blades are the only thing visible; above the second
## they are fully replaced by the translucent swept disc.  The menu idle spin
## (240 RPM) stays below the fade, so the hangar always shows real blades.
const BLADE_FADE_START := 350.0
const BLADE_FADE_END := 900.0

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
		var rpm: float = 240.0 # Menu idle spin (4 rev/s - smooth, visible rotation without wagon-wheel aliasing)
		if has_rpms and not rpms.is_empty():
			# The flight model has four physical motors; the six-rotor visual
			# maps them onto its six pivots.
			rpm = float(rpms[i % rpms.size()])
		var dir: float = float(pivot.get_meta("spin_dir", 1.0))
		# Preserve direction and the zero-RPM stop, but squeeze the enormous
		# physical RPM into a range the eye can actually resolve.
		var visual_rpm: float = signf(rpm) * minf(absf(rpm), MAX_VISUAL_RPM)
		# Any armed motor still turns: never freeze a live propeller.
		if absf(rpm) > 50.0 and absf(visual_rpm) < 180.0:
			visual_rpm = signf(rpm) * 180.0
		var rad_step: float = visual_rpm * (TAU / 60.0) * delta * dir
		var axis: Vector3 = pivot.get_meta("spin_axis", Vector3.UP)
		pivot.rotate_object_local(axis, rad_step)
		var blade_fade := smoothstep(BLADE_FADE_START, BLADE_FADE_END, absf(rpm))
		var disc: MeshInstance3D = null
		if pivot.has_meta("blur_disc"):
			disc = pivot.get_meta("blur_disc") as MeshInstance3D
		var disc_mat: StandardMaterial3D = null
		if pivot.has_meta("blur_mat"):
			disc_mat = pivot.get_meta("blur_mat") as StandardMaterial3D
		if disc != null and is_instance_valid(disc) and disc_mat != null:
			if blade_fade <= 0.001:
				disc.visible = false
				disc_mat.albedo_color.a = 0.0
			else:
				disc.visible = true
				disc_mat.albedo_color.a = lerpf(0.08, 0.34, blade_fade)
		# Cross-fade the real blades out as the disc comes in.  The motor bell,
		# vents and prop nut are not part of the prop node, so they stay fully
		# visible at every RPM.
		var blades = pivot.get_meta("blade_meshes", [])
		if blades is Array:
			for b in blades:
				var mi := b as MeshInstance3D
				if mi == null or not is_instance_valid(mi):
					continue
				mi.transparency = blade_fade
				mi.visible = blade_fade < 0.995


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


static func _attach_blur_disc(pivot: Node3D, prop_node: Node3D, prop_d: float,
		tint: Color, spin_rot: Vector3) -> void:
	if pivot == null:
		return
	# Remember the authored blades so the animation can cross-fade them out.
	# This is the whole prop subtree, never the motor bell/vents or the disc.
	var blades: Array[MeshInstance3D] = []
	if prop_node != null:
		blades = _prop_meshes(prop_node)
	pivot.set_meta("blade_meshes", blades)
	var existing := pivot.find_child("PropBlurDisc", false, false) as MeshInstance3D
	if existing != null:
		pivot.set_meta("blur_disc", existing)
		if existing.material_override is StandardMaterial3D:
			pivot.set_meta("blur_mat", existing.material_override)
		return
	var lum := tint.get_luminance()
	var disc_tint := tint.lightened((0.30 - lum) * 1.25) if lum < 0.30 else tint.lightened(0.18)
	disc_tint.a = 0.0
	var disc_mat := StandardMaterial3D.new()
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# The mesh carries the radial alpha ramp; the material alpha animates the
	# whole blur in/out.  A hard-edged cylinder rim was what produced the
	# straight "cut" across the disc when it met the frame or the hub.
	disc_mat.vertex_color_use_as_albedo = true
	disc_mat.albedo_color = disc_tint

	var piv_scale := maxf(absf(pivot.scale.x), 0.1)
	# Derive the swept radius from the real blade vertices instead of an
	# independent prop_d estimate.  The old disc was 76.8 % of the blade
	# radius, so the tips always stuck out past the blur.
	var tip_radius := _blade_tip_radius(pivot, prop_node)
	if tip_radius < 0.001:
		tip_radius = maxf(prop_d * 0.0254 * 0.36, 0.02)
	var hub_radius := _hub_radius(pivot, prop_node)
	# Start the blur just outside the motor bell: the old disc intersected the
	# bell and its silhouette looked like a clipped inner edge.
	var inner_radius := clampf(maxf(hub_radius * 1.04, tip_radius * 0.10),
			0.002, tip_radius * 0.55)
	# A small halo beyond the tips keeps the soft alpha ramp from eating into
	# the swept area: the mesh has an explicit ring at the real tip radius, so
	# the blur stays opaque there and only the halo fades out.
	var outer_radius := tip_radius * 1.07
	var disc_mesh := _make_blur_disc_mesh(inner_radius, tip_radius, outer_radius)
	# Give the surface its own material too: an ArrayMesh surface without one
	# makes the renderer complain about null materials when the model is freed.
	disc_mesh.surface_set_material(0, disc_mat)

	var disc := MeshInstance3D.new()
	disc.name = "PropBlurDisc"
	disc.mesh = disc_mesh
	disc.material_override = disc_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visible = false
	disc.rotation = spin_rot
	var disc_pos := Vector3.ZERO
	if prop_node != null and prop_node != pivot and prop_node.get_parent() == pivot:
		disc_pos = prop_node.position
	# Sit the blur on the blade plane (a hair above it) instead of sinking it
	# into the motor bell.  It is invisible below the fade threshold anyway.
	var axis := Basis.from_euler(spin_rot) * Vector3.UP
	disc.position = disc_pos + axis * (0.0015 / piv_scale)
	pivot.add_child(disc)
	pivot.set_meta("blur_disc", disc)
	pivot.set_meta("blur_mat", disc_mat)


## Transform of `node` relative to `ancestor`, using local transforms only so it
## also works for menu previews that are not parented into the scene tree yet.
static func _xf_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Largest horizontal distance of any blade vertex from the pivot's spin axis.
static func _blade_tip_radius(pivot: Node3D, prop_node: Node3D) -> float:
	if pivot == null or prop_node == null:
		return 0.0
	return _max_mesh_radius(prop_node, pivot, null)


## Largest horizontal radius of the motor bell/vents under the pivot.  Used to
## start the blur outside the hub instead of slicing through it.
static func _hub_radius(pivot: Node3D, prop_node: Node3D) -> float:
	if pivot == null:
		return 0.0
	return _max_mesh_radius(pivot, pivot, prop_node)


static func _max_mesh_radius(root: Node, pivot: Node3D, skip: Node) -> float:
	var best := 0.0
	for mi in _prop_meshes(root):
		if mi == null or mi.mesh == null:
			continue
		if skip != null and (mi == skip or skip.is_ancestor_of(mi)):
			continue
		if String(mi.name).contains("PropBlurDisc"):
			continue
		var xf := _xf_relative_to(mi, pivot)
		for s in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var q: Vector3 = xf * v
				var r := sqrt(q.x * q.x + q.z * q.z)
				if r > best:
					best = r
	return best


## Flat annulus with a radial alpha ramp.  The ring at `tip_radius` is fully
## opaque, so the blur covers the whole swept area; only the narrow halo past
## the tips fades to zero.  That removes both the hard circular rim and the
## straight "cut" that appeared when the old cylinder was clipped.
static func _make_blur_disc_mesh(inner_radius: float, tip_radius: float,
		outer_radius: float) -> ArrayMesh:
	var segments := 56
	var rings := 5
	var radii: Array[float] = []
	var alphas: Array[float] = []
	for r in range(rings + 1):
		var t := float(r) / float(rings)
		radii.append(lerpf(inner_radius, tip_radius, t))
		alphas.append(smoothstep(0.0, 0.08, t))
	# Explicit halo ring: alpha 0 at the outer edge, so the rim is soft.
	radii.append(outer_radius)
	alphas.append(0.0)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for r in range(radii.size()):
		var radius := radii[r]
		var alpha := alphas[r]
		for s in range(segments):
			var ang := TAU * float(s) / float(segments)
			verts.append(Vector3(cos(ang) * radius, 0.0, sin(ang) * radius))
			colors.append(Color(1.0, 1.0, 1.0, alpha))
			normals.append(Vector3.UP)
	for r in range(radii.size() - 1):
		var base_a := r * segments
		var base_b := (r + 1) * segments
		for s in range(segments):
			var s2 := (s + 1) % segments
			indices.append(base_a + s)
			indices.append(base_b + s)
			indices.append(base_b + s2)
			indices.append(base_a + s)
			indices.append(base_b + s2)
			indices.append(base_a + s2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _paint(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


## Blades are thin twisted airfoils authored from open-ended sections.  A stock
## single-sided material made them vanish whenever the back face turned toward
## the camera (hangar turntable, chase cam), which read as "static/invisible"
## propellers.  Double-sided shading plus a rim term keeps every blade readable
## from any angle while preserving the per-airframe tint.
static func _prop_material(tint: Color) -> StandardMaterial3D:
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
					var dup := sm.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, dup)
			elif src == null:
				var mat := StandardMaterial3D.new()
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(s, mat)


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
	var mat := StandardMaterial3D.new()
	var p := DroneCatalog.preset(preset_index)
	var idx := _profile_index_for(p, preset_index)
	var tint: Color = p.get("motor_tint", MOTOR_TINTS[idx % MOTOR_TINTS.size()])
	mat.albedo_color = tint
	mat.roughness = 0.42
	mat.metallic = 0.62
	_apply_material_skip(motor, prop, mat)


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



