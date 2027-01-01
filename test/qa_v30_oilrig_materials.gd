extends Node

var _fails := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		print("[MAT-TEST] PASS ", label)
	else:
		_fails += 1
		print("[MAT-TEST] FAIL ", label)


func _ready() -> void:
	Global.menu_settings["selected_map"] = "oilrig"
	Global.play_mode = Global.PlayMode.TRAINING
	DroneCatalog.apply(0)
	var packed := load("res://sceneries/OilRigLevel.tscn") as PackedScene
	var level := packed.instantiate()
	add_child(level)
	for _i in range(600):
		if level.is_level_ready:
			break
		await get_tree().physics_frame
	_check(level.is_level_ready, "Oil rig finished loading")
	var inst := level.find_child("OilRigMap", true, false)
	print("[MAT-TEST] instance=", inst)
	_check(inst != null, "OilRigMap інстанційовано")
	var entry := preload("res://scripts/util/map_registry.gd").get_entry("oilrig")
	_check(entry.freestyle and not entry.combat, "Oil rig stays freestyle only")
	for ship_name in ["OffshorePatrol", "OffshoreCorvette"]:
		var ship := level.get_node_or_null(ship_name) as Node3D
		_check(ship != null, ship_name + " scenic model")
		if ship == null:
			continue
		_check(ship.find_children("*", "CollisionObject3D", true, false).is_empty(),
				ship_name + " no collision or damage triggers")
		var parts := ship.find_children("*", "MeshInstance3D", true, false)
		_check(parts.size() == 1 and parts[0].mesh.get_surface_count() == 1,
				ship_name + " single surface")
		var start := ship.position
		var bow := ship.basis.z if ship_name == "OffshorePatrol" else -ship.basis.z
		level._update_scenic_ships(0.2)
		_check((ship.position - start).dot(bow) > 0.4 and absf(ship.position.y) < 0.1,
				ship_name + " moves bow first at water level")
	if inst != null:
		var total := 0
		var overridden := 0
		var textured := 0
		var names := {}
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			total += 1
			var mat := (mi as MeshInstance3D).get_active_material(0)
			if mat == null:
				continue
			var nm := String(mat.resource_name)
			names[nm] = int(names.get(nm, 0)) + 1
			if (mi as MeshInstance3D).material_override != null or (mi as MeshInstance3D).get_surface_override_material_count() > 0:
				overridden += 1
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture != null:
				textured += 1
			elif mat is ShaderMaterial and nm in ["MAT_Deck", "MAT_Structures"]:
				if mat.get_shader_parameter("albedo_tex") is Texture2D:
					textured += 1
		print("[MAT-TEST] meshes=", total, " overridden=", overridden, " textured=", textured)
		print("[MAT-TEST] names=", names)
		_check(textured >= 70, "текстуровані атлас-матеріали відновлено (%d)" % textured)
		var ocean := inst.find_child("Ocean", true, false) as MeshInstance3D
		_check(ocean != null, "Ocean вузол присутній")
		if ocean != null:
			var om = ocean.get_active_material(0)
			_check(om is ShaderMaterial, "Ocean використовує ShaderMaterial")
			if om is ShaderMaterial:
				var sm := om as ShaderMaterial
				_check(sm.get_shader_parameter("wave_a") != null, "wave_a зв'язаний")
				_check(sm.get_shader_parameter("wave_b") != null, "wave_b зв'язаний")
				_check(sm.get_shader_parameter("foam_mask") != null, "foam_mask зв'язаний")
				_check(sm.get_shader_parameter("foam_strength") == null, "без фіктивного override foam_strength")
				var deep = sm.get_shader_parameter("deep_color")
				_check(deep is Color and deep.b > deep.g and deep.g > deep.r,
						"Weather pass sets a blue deep water tint")
		var water_kill := inst.find_child("WaterKillZone", true, false)
		_check(water_kill != null, "WaterKillZone присутній")
		var p1 := inst.find_child("Platform_core_01", true, false) as Node3D
		var d2 := inst.find_child("Derrick_02", true, false) as Node3D
		_check(p1 != null and p1.scale.y >= 9.0,
				"Platform_core_01 вертикальний масштаб >= 9.0 (%s)" % [str(p1.scale) if p1 != null else "null"])
		_check(d2 != null and absf(inst.to_local(d2.global_position).y - 364.8) < 1.0,
				"Derrick_02 sits on the deck at rig-local y=364.8")
		var col_node := inst.find_child("MapColliders", true, false)
		var slab_ok := false
		if col_node != null:
			for ch in col_node.get_children():
				if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
					var bs := ((ch as CollisionShape3D).shape as BoxShape3D).size
					if bs.x > 400.0 and bs.y < 20.0 and bs.z > 100.0:
						slab_ok = true
						break
		_check(slab_ok, "MapColliders deck_slab горизонтальний (x>400, y<20, z>100)")
	level.queue_free()
	for _f in range(3):
		await get_tree().process_frame
	print("[MAT-TEST] failures=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
