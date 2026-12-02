extends Node
## Prop blur regression: the motion disc must match the real swept blade radius,
## fade radially to zero at its rim, and cross-fade with the authored blades so
## the two never read as separate propellers.

const IDS := ["quad5", "freestyle_3", "freestyle_5", "freestyle_7"]

var _failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("[PROP_DISC] PASS ", label)
	else:
		_failures += 1
		push_error("[PROP_DISC] FAIL " + label)


func _preset_index(id: String) -> int:
	for i in range(DroneCatalog.PRESETS.size()):
		if str(DroneCatalog.PRESETS[i].get("id", "")) == id:
			return i
	return -1


func _run() -> void:
	for id in IDS:
		var index := _preset_index(id)
		_check(index >= 0, id + " preset exists")
		if index < 0:
			continue
		var holder := Node3D.new()
		holder.name = "Holder_" + id
		add_child(holder)
		var model := DroneCatalog.attach_model(holder, index)
		_check(model != null, id + " model attaches")
		if model == null:
			continue
		_check_model(model, id)
		holder.queue_free()
	await get_tree().process_frame
	print("[PROP_DISC] failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _check_model(model: Node3D, id: String) -> void:
	var pivots: Array = model.get_meta("prop_pivots", [])
	_check(pivots.size() == 4, id + " has four prop pivots (%d)" % pivots.size())
	var checked := 0
	for p in pivots:
		var pivot := p as Node3D
		if pivot == null:
			continue
		var disc := pivot.find_child("PropBlurDisc", false, false) as MeshInstance3D
		_check(disc != null, id + " pivot has a blur disc")
		if disc == null:
			continue
		checked += 1
		var prop := pivot.find_child("propeller_*", true, false) as Node3D
		_check(prop != null, id + " pivot has a prop node")
		if prop == null:
			continue
		var tip := DronePropellerSystem._blade_tip_radius(pivot, prop)
		var arrays := disc.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var inner := INF
		var outer := 0.0
		var tip_alpha := 0.0
		for i in range(verts.size()):
			var v := verts[i]
			var r := sqrt(v.x * v.x + v.z * v.z)
			inner = minf(inner, r)
			outer = maxf(outer, r)
			if absf(r - tip) <= maxf(tip * 0.01, 0.0005):
				tip_alpha = maxf(tip_alpha, cols[i].a)
		_check(tip > 0.001, id + " blade tip radius is measurable")
		_check(outer >= tip * 0.99 and outer <= tip * 1.08,
				"%s disc radius %.4f matches blade tip %.4f" % [id, outer, tip])
		_check(tip_alpha > 0.95,
				"%s disc is opaque at the blade tip (alpha %.2f)" % [id, tip_alpha])
		_check(inner > 0.001 and inner < outer * 0.75,
				"%s disc starts outside the hub (%.4f..%.4f)" % [id, inner, outer])
		_check(disc.mesh is ArrayMesh, id + " disc uses the radial mesh, not a cylinder")
		_check(disc.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				id + " disc casts no shadow")
		var mat := disc.material_override as StandardMaterial3D
		_check(mat != null and mat.vertex_color_use_as_albedo,
				id + " disc uses the vertex alpha ramp")

		var blades: Array = pivot.get_meta("blade_meshes", [])
		_check(blades.size() > 0, id + " blade meshes are tracked")
		var bell := pivot.find_child("motor_*_bell", true, false) as MeshInstance3D
		if bell == null:
			bell = pivot.find_child("NewMotorBell", true, false) as MeshInstance3D

		# Menu idle: authored blades only, no disc.
		DroneCatalog.animate_propellers(model, 1.0 / 60.0)
		_check(not disc.visible and is_zero_approx(mat.albedo_color.a),
				id + " idle spin shows blades, not the disc")
		_check(_blades_visible(blades), id + " idle spin keeps the blades visible")

		# Zero RPM: blades fully opaque, disc gone.
		DroneCatalog.animate_propellers(model, 1.0 / 60.0, [0.0, 0.0, 0.0, 0.0])
		_check(_blades_visible(blades), id + " disarmed blades stay visible")
		_check(not disc.visible, id + " disarmed disc stays hidden")

		# Full RPM: blades replaced by the disc, motor bell stays.
		DroneCatalog.animate_propellers(model, 1.0 / 60.0, [20000.0, 20000.0, 20000.0, 20000.0])
		_check(disc.visible and mat.albedo_color.a > 0.30,
				id + " full RPM shows the translucent disc")
		_check(not _blades_visible(blades), id + " full RPM hides the 3D blades")
		if bell != null:
			_check(bell.is_visible_in_tree(), id + " motor bell stays visible at full RPM")
	_check(checked == 4, id + " checked all four discs (%d)" % checked)


func _blades_visible(blades: Array) -> bool:
	for b in blades:
		var mi := b as MeshInstance3D
		if mi != null and mi.visible and mi.transparency < 0.99:
			return true
	return false
