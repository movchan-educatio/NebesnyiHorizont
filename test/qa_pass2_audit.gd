extends Node

const AirportScript := preload("res://sceneries/AirportLevel.gd")
const FT := preload("res://scripts/util/frontline_terrain.gd")
const LisMaskScript := preload("res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd")

var _passes := 0
var _failures := 0


func _ready() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS2_AUDIT] PASS: %s" % msg)
	else:
		_failures += 1
		push_error("[PASS2_AUDIT] FAIL: %s" % msg)


func _run_all() -> void:
	var tree := get_tree()
	var saved_map := String(Global.menu_settings.get("selected_map", "oilrig"))
	var saved_mode := int(Global.play_mode)
	var saved_mission := int(Global.combat_mission)
	var saved_special := int(Global.special_mission)
	var saved_combat_train := bool(Global.combat_training)

	await _audit_airport(tree)
	await _audit_promzona(tree)
	await _audit_lis(tree)
	await _audit_ruins(tree)
	await _audit_oilrig(tree)
	_audit_mission_catalog()

	Global.menu_settings["selected_map"] = saved_map
	Global.play_mode = saved_mode
	Global.combat_mission = saved_mission
	Global.special_mission = saved_special
	Global.combat_training = saved_combat_train

	print("[PASS2_AUDIT] SUMMARY passes=%d failures=%d" % [_passes, _failures])
	tree.quit(0 if _failures == 0 else 1)


func _spawn_level(tree: SceneTree, path: String) -> Node:
	var ps := load(path) as PackedScene
	var level := ps.instantiate()
	tree.root.add_child(level)
	for _i in range(4):
		await tree.process_frame
		await tree.physics_frame
	return level


func _despawn_level(tree: SceneTree, level: Node) -> void:
	if level != null and is_instance_valid(level):
		level.queue_free()
	for _i in range(2):
		await tree.process_frame


func _audit_airport(tree: SceneTree) -> void:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 2
	Global.special_mission = 0
	Global.combat_training = false
	Global.menu_settings["selected_map"] = "airport"
	var lvl := await _spawn_level(tree, "res://sceneries/AirportLevel.tscn")

	_check(float(lvl.get("MAP_GROUND_SAFE")) >= 950.0, "Airport MAP_GROUND_SAFE >= 950m (2100m DAP)")
	_check(float(lvl.get("MAP_FLIGHT_BOUND")) >= 1030.0, "Airport MAP_FLIGHT_BOUND >= 1030m")

	# Matte concrete + exponential fog checks
	var mats: Dictionary = lvl.get("_mats")
	for mk in ["ApronSlab", "ConcreteSlab", "ConcreteDark", "Asphalt"]:
		var m := mats.get(mk) as StandardMaterial3D
		_check(m != null and m.roughness >= 0.85 and m.metallic <= 0.05,
				"Airport material %s is matte (rough=%.2f metal=%.2f)" % [mk, m.roughness if m else 0.0, m.metallic if m else 1.0])

	var we := lvl.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_check(we != null and we.environment != null and we.environment.fog_enabled \
			and we.environment.fog_mode == Environment.FOG_MODE_EXPONENTIAL \
			and not we.environment.volumetric_fog_enabled,
			"Airport exponential atmospheric fog enabled & volumetric fog disabled")

	# Real MultiMesh trees & zero cone trees
	var trees := lvl.find_children("AirportTree_*", "MultiMeshInstance3D", true, false)
	var total_trees := 0
	for t in trees:
		var mmi := t as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			total_trees += mmi.multimesh.instance_count
	_check(total_trees >= 150, "Airport MultiMesh trees >= 150 (%d)" % total_trees)
	_check(lvl.find_child("*ConeTree*", true, false) == null, "Airport has no legacy cone trees")

	# Terrain-only steppe grass check across all chunked batches
	var grass_nodes := lvl.find_children("AirportSteppeGrass*", "MultiMeshInstance3D", true, false)
	var grass_total := 0
	var grass_bad := 0
	for gn in grass_nodes:
		var gmmi := gn as MultiMeshInstance3D
		if gmmi == null or gmmi.multimesh == null:
			continue
		grass_total += gmmi.multimesh.instance_count
		for p in _mmi_world_points(gmmi):
			if not bool(lvl.call("_is_terrain_grass_allowed", p.x, p.z)):
				grass_bad += 1
	_check(grass_total > 500, "Airport steppe grass present (%d)" % grass_total)
	_check(grass_bad == 0, "Airport grass strictly off runway/apron/roads/buildings (bad=%d)" % grass_bad)

	# Clear fly-through sweep through Hangar A, B, C open corridors (X-axis bore in Hangar.glb)
	var space := (lvl as Node3D).get_world_3d().direct_space_state
	for hi in range(AirportScript.HANGAR_CORRIDORS.size()):
		var h: Array = AirportScript.HANGAR_CORRIDORS[hi]
		var hc: Vector3 = h[0]
		var hyaw := float(h[1])
		var gy := float(lvl.call("_surface_h", hc.x, hc.z))
		var axis := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, hyaw)
		var p_from := Vector3(hc.x, gy + 3.0, hc.z) - axis * 26.0
		var p_to := Vector3(hc.x, gy + 3.0, hc.z) + axis * 26.0
		var q := PhysicsRayQueryParameters3D.create(p_from, p_to, 1)
		var hit := space.intersect_ray(q)
		var hit_col := String((hit.get("collider") as Node).name) if (not hit.is_empty() and hit.get("collider") is Node) else ""
		var hit_par := String((hit.get("collider") as Node).get_parent().name) if (not hit.is_empty() and hit.get("collider") is Node and (hit.get("collider") as Node).get_parent() != null) else ""
		_check(hit.is_empty(), "Hangar corridor %d unobstructed fly-through (hit=%s col=%s/%s)" % [hi, str(hit.get("position", "")), hit_par, hit_col])

	# HUD non-overlap audit at 1280x590
	tree.root.size = Vector2i(1280, 590)
	if lvl.has_method("apply_hud_customization"):
		lvl.call("apply_hud_customization")
	for _f in range(3):
		await tree.process_frame
	var hud := lvl.get("_hud") as Node
	if hud == null:
		hud = lvl.get_node_or_null("HUD")
	var chud := lvl.find_child("CombatHUD", true, false)
	var rects: Dictionary = {}
	if hud != null:
		for n in ["TelemetryLeftRow", "MissionBadgeRow", "TelemetryRightRow", "TopBannerStack"]:
			var c := hud.get_node_or_null(n) as Control
			if c != null and c.visible:
				rects[n] = c.get_global_rect()
	var rst := lvl.find_child("DesktopResetButton", true, false) as Control
	if rst != null and rst.visible:
		rects["DesktopResetButton"] = rst.get_global_rect()
	if chud != null:
		var tr := chud.get_node_or_null("Root/TopRight") as Control
		if tr != null and tr.visible:
			rects["CombatHUD_TopRight"] = tr.get_global_rect()
	rects["CenterReticle"] = Rect2(640.0 - 52.0, 295.0 - 44.0, 104.0, 88.0)

	var keys := rects.keys()
	var hud_overlaps := 0
	for i in range(keys.size()):
		for j in range(i + 1, keys.size()):
			var ra: Rect2 = rects[keys[i]]
			var rb: Rect2 = rects[keys[j]]
			if ra.intersects(rb):
				hud_overlaps += 1
				push_error("[PASS2_AUDIT] HUD overlap: %s %s vs %s %s" % [keys[i], str(ra), keys[j], str(rb)])
	_check(rects.size() >= 5 and hud_overlaps == 0,
			"Combat HUD has >=5 controls and 0 rect overlaps at 1280x590 (rects=%d overlaps=%d)" % [rects.size(), hud_overlaps])

	await _despawn_level(tree, lvl)


func _audit_promzona(tree: SceneTree) -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = "promzona_plavni"
	var lvl := await _spawn_level(tree, "res://sceneries/PromzonaPlavniLevel.tscn")
	_check(float(lvl.get("MAP_GROUND_SAFE")) >= 950.0, "Promzona 3x MAP_GROUND_SAFE >= 950m")
	_check(float(lvl.get("MAP_FLIGHT_BOUND")) >= 1080.0, "Promzona 3x MAP_FLIGHT_BOUND >= 1080m")

	var tufts := lvl.find_child("FieldTufts", true, false) as MultiMeshInstance3D
	var bad_tufts := 0
	for p in _mmi_world_points(tufts):
		if FT.is_grass_forbidden("promzona_plavni", p.x, p.z, 0.06):
			bad_tufts += 1
	_check(bad_tufts == 0, "Promzona FieldTufts strictly on terrain (bad=%d)" % bad_tufts)

	var fgrass := lvl.get_node_or_null("FollowGrass") as MultiMeshInstance3D
	var bad_follow := 0
	if fgrass != null:
		for ch in [fgrass] + fgrass.get_children():
			var mmi := ch as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var pts := _mmi_world_points(mmi)
			for i in range(mini(pts.size(), 500)):
				var p: Vector3 = pts[i]
				if FT.is_grass_forbidden("promzona_plavni", p.x, p.z, 0.06):
					bad_follow += 1
	_check(bad_follow == 0, "Promzona FollowGrass strictly on terrain (bad=%d)" % bad_follow)

	await _despawn_level(tree, lvl)


func _audit_lis(tree: SceneTree) -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = "lis_forest_freestyle"
	var lvl := await _spawn_level(tree, "res://sceneries/LisLevel.tscn")
	_check(float(lvl.get("MAP_GROUND_SAFE")) >= 830.0, "Lis 3x MAP_GROUND_SAFE >= 830m")
	_check(lvl.find_child("OuterForestTerrain", true, false) != null, "Lis outer terrain ring present")
	var excl: Array = lvl.get("_lis_outpost_exclusions")
	var bad_grass := 0
	for n in lvl.find_children("mm_ext_grass*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		for p in _mmi_world_points(mmi):
			var rx := LisMaskScript.river_center_x(p.z)
			var rhw := LisMaskScript.river_half_width(p.z)
			if absf(p.x - rx) < rhw + 6.0:
				bad_grass += 1
				continue
			for r in excl:
				if (r as Rect2).has_point(Vector2(p.x, p.z)):
					bad_grass += 1
					break
	_check(bad_grass == 0, "Lis outer grass strictly outside river and outpost pads (bad=%d)" % bad_grass)
	await _despawn_level(tree, lvl)


func _audit_ruins(tree: SceneTree) -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = "ruins"
	var lvl := await _spawn_level(tree, "res://sceneries/RuinsLevel.tscn")
	_check(float(lvl.get("MAP_GROUND_SAFE")) >= 710.0, "Ruins 3x MAP_GROUND_SAFE >= 710m")
	var og := lvl.find_child("RuinsOuterLotGrass", true, false) as MultiMeshInstance3D
	_check(og != null and og.multimesh != null and og.multimesh.instance_count > 500,
			"Ruins outer dirt-lot grass present (%d)" % (og.multimesh.instance_count if og and og.multimesh else 0))
	var road_excl: Array = lvl.get("_paved_road_exclusions")
	var bad_ruins := 0
	for p in _mmi_world_points(og):
		if bool(lvl.call("_in_building_footprint", p.x, p.z, 2.5)):
			bad_ruins += 1
			continue
		for rb in road_excl:
			if (rb as Rect2).has_point(Vector2(p.x, p.z)):
				bad_ruins += 1
				break
	_check(bad_ruins == 0, "Ruins outer grass strictly off roads and buildings (bad=%d)" % bad_ruins)
	await _despawn_level(tree, lvl)


func _audit_oilrig(tree: SceneTree) -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = "oilrig"
	var lvl := await _spawn_level(tree, "res://sceneries/OilRigLevel.tscn")
	_check(float(lvl.get("MAP_GROUND_SAFE")) >= 1250.0, "OilRig 3x MAP_GROUND_SAFE >= 1250m")
	_check(lvl.find_child("SatelliteRig_3", true, false) != null, "OilRig 4 satellite platforms present")
	_check(lvl.find_child("OffshoreTanker_2", true, false) != null, "OilRig 3 offshore tankers present")
	await _despawn_level(tree, lvl)


func _audit_mission_catalog() -> void:
	var maps := ["airport", "promzona_plavni", "lis_forest_freestyle", "ruins", "oilrig"]
	for mp in maps:
		var sp := MissionCatalog.get_spec(Global.PlayMode.COMBAT, 2, 0, mp, false, 1)
		_check(not String(sp.get("code", "")).is_empty()
				and (sp.get("stages", []) as Array).size() >= 2
				and not String(sp.get("win_condition", "")).is_empty()
				and not String(sp.get("fail_condition", "")).is_empty()
				and int(sp.get("reward_coins", 0)) > 0,
				"MissionCatalog spec valid for map=%s" % mp)
	for s_id in [1, 2, 6, 10, 13]:
		var sp := MissionCatalog.get_spec(Global.PlayMode.COMBAT, 1, s_id, "airport", false, 2)
		_check(String(sp.get("code", "")) == ("OP-%02d" % s_id) and int(sp.get("reward_coins", 0)) > 0,
				"MissionCatalog special op OP-%02d valid" % s_id)


func _mmi_world_points(mmi: MultiMeshInstance3D) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if mmi == null or mmi.multimesh == null:
		return pts
	if mmi.has_meta("qa_instance_transforms"):
		var raw: Array = mmi.get_meta("qa_instance_transforms")
		for xf_v in raw:
			var xf := xf_v as Transform3D
			var o := xf.origin
			# Airport SteppeGrass stores local chunk-relative origin, whereas FieldTufts & scatter_multimesh expanded store world coords.
			if mmi.name.begins_with("AirportSteppeGrass"):
				pts.append(mmi.global_transform * o)
			else:
				pts.append(o if mmi.name.begins_with("mm_ext_") else mmi.global_transform * o)
		return pts
	if mmi.has_meta("qa_chunk_buffer"):
		var buf: PackedFloat32Array = mmi.get_meta("qa_chunk_buffer")
		var n := int(buf.size() / 12)
		var gpos := mmi.global_position
		for i in range(n):
			var j := i * 12
			pts.append(gpos + Vector3(buf[j + 3], buf[j + 7], buf[j + 11]))
		return pts
	var mm := mmi.multimesh
	for i in range(mm.instance_count):
		pts.append(mmi.global_transform * mm.get_instance_transform(i).origin)
	return pts
