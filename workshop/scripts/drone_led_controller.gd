class_name DroneLEDController
extends RefCounted

## 6-Zone, 7-Mode Emission LED Lighting System for DRONE WORKSHOP (Section 17).
## Implemented strictly via lightweight GPU emission materials (`led_emission.gdshader`)
## with ZERO per-LED dynamic light sources — smooth 60 FPS on Android/iOS LOWSPEC and PC.

const LED_SHADER: Shader = preload("res://workshop/shaders/led_emission.gdshader")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

const ZONE_ORDER: Array[String] = [
	"front", "rear", "arms", "motors", "underglow", "status"
]

const ZONE_LABELS := {
	"front": {"ua": "Передні LED", "en": "Front LEDs"},
	"rear": {"ua": "Задні LED", "en": "Rear LEDs"},
	"arms": {"ua": "Промені (Arms)", "en": "Arms LEDs"},
	"motors": {"ua": "Кільця моторів", "en": "Motor LEDs"},
	"underglow": {"ua": "Нижнє підсвічування", "en": "Underglow"},
	"status": {"ua": "Статус-індикатор", "en": "Status LEDs"},
}

const MODE_ORDER: Array[String] = [
	"static", "breathing", "pulse", "wave", "rainbow", "alternating", "custom_two"
]

const MODE_META := {
	"static": {"ua": "Статичне", "en": "Static", "code": 0},
	"breathing": {"ua": "Дихання", "en": "Breathing", "code": 1},
	"pulse": {"ua": "Пульс", "en": "Pulse", "code": 2},
	"wave": {"ua": "Хвиля", "en": "Wave", "code": 3},
	"rainbow": {"ua": "Веселка", "en": "Rainbow", "code": 4},
	"alternating": {"ua": "Почергове", "en": "Alternating", "code": 5},
	"custom_two": {"ua": "Два кольори", "en": "Two Colors", "code": 6},
}

const RIG_NODE_NAME := "WorkshopLEDRig"


static func get_zone_label(zone_id: String, english: bool = false) -> String:
	var d: Dictionary = ZONE_LABELS.get(zone_id, {})
	if d.is_empty():
		return zone_id.capitalize()
	return str(d["en" if english else "ua"])


static func get_mode_label(mode_id: String, english: bool = false) -> String:
	var d: Dictionary = MODE_META.get(mode_id, MODE_META["static"])
	return str(d["en" if english else "ua"])


static func get_mode_code(mode_id: String) -> int:
	var d: Dictionary = MODE_META.get(mode_id, MODE_META["static"])
	return int(d.get("code", 0))


static func make_default_led_config() -> Dictionary:
	var zones: Dictionary = {}
	zones["front"] = {"enabled": true, "color": "#00E5FF"}
	zones["rear"] = {"enabled": true, "color": "#FF2E91"}
	zones["arms"] = {"enabled": true, "color": "#FFE100"}
	zones["motors"] = {"enabled": false, "color": "#FFE100"}
	zones["underglow"] = {"enabled": false, "color": "#00E5FF"}
	zones["status"] = {"enabled": true, "color": "#42F568"}
	return {
		"customized": false,
		"enabled": true,
		"sync_zones": true,
		"front_rear_split": false,
		"mode": "static",
		"brightness": 1.35,
		"speed": 1.0,
		"primary_color": "#FFE100",
		"secondary_color": "#00E5FF",
		"front_color": "#00E5FF",
		"rear_color": "#FF2E91",
		"zones": zones,
	}


static func sanitize_led_config(raw: Variant) -> Dictionary:
	var base := make_default_led_config()
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	var mode_id := str(d.get("mode", "static")).strip_edges().to_lower()
	if not MODE_META.has(mode_id):
		mode_id = "static"
	var out := {
		"customized": bool(d.get("customized", false)),
		"enabled": bool(d.get("enabled", true)),
		"sync_zones": bool(d.get("sync_zones", true)),
		"front_rear_split": bool(d.get("front_rear_split", false)),
		"mode": mode_id,
		"brightness": clampf(float(d.get("brightness", 1.35)), 0.15, 2.2),
		"speed": clampf(float(d.get("speed", 1.0)), 0.25, 2.6),
		"primary_color": _norm_hex(str(d.get("primary_color", "#FFE100")), "#FFE100"),
		"secondary_color": _norm_hex(str(d.get("secondary_color", "#00E5FF")), "#00E5FF"),
		"front_color": _norm_hex(str(d.get("front_color", "#00E5FF")), "#00E5FF"),
		"rear_color": _norm_hex(str(d.get("rear_color", "#FF2E91")), "#FF2E91"),
		"zones": {},
	}
	var raw_zones: Variant = d.get("zones", {})
	var base_zones: Dictionary = base["zones"]
	for zid in ZONE_ORDER:
		var bz: Dictionary = base_zones[zid]
		var rz: Dictionary = (raw_zones as Dictionary).get(zid, bz) if (raw_zones is Dictionary and (raw_zones as Dictionary).get(zid) is Dictionary) else bz
		(out["zones"] as Dictionary)[zid] = {
			"enabled": bool(rz.get("enabled", bz["enabled"])),
			"color": _norm_hex(str(rz.get("color", bz["color"])), str(bz["color"])),
		}
	return out


static func _norm_hex(s: String, fallback: String) -> String:
	var n := PaletteScript.normalize_hex(s)
	return n if not n.is_empty() else fallback


## Applies the full LED configuration to both native `leds` meshes AND modular 6-zone
## LED diffuser strips cleanly mounted on the drone's real hardpoints.
static func apply_lighting(model: Node3D, classification: Dictionary,
		hardpoints: Dictionary, led_cfg: Dictionary, quality_level: int = 1) -> void:
	if model == null or not is_instance_valid(model):
		return
	var cfg := sanitize_led_config(led_cfg)
	var is_custom := bool(cfg.get("customized", false))
	var existing_rig := model.get_node_or_null(RIG_NODE_NAME) as Node3D

	if not is_custom:
		if existing_rig != null:
			existing_rig.visible = false
			for ch in existing_rig.get_children():
				if ch is MeshInstance3D:
					(ch as MeshInstance3D).visible = false
					(ch as MeshInstance3D).set_meta("workshop_led_disabled", true)
		_restore_native_leds(model, classification)
		return

	if existing_rig == null:
		existing_rig = _build_led_rig(model, hardpoints)
	else:
		_reposition_led_rig(existing_rig, hardpoints)

	var master_on := bool(cfg["enabled"])
	existing_rig.visible = master_on

	var mode_code := get_mode_code(str(cfg["mode"]))
	var brightness := float(cfg["brightness"])
	var speed := float(cfg["speed"])
	var sync_all := bool(cfg["sync_zones"])
	var fr_split := bool(cfg["front_rear_split"])
	var prim_col := PaletteScript.parse_hex(str(cfg["primary_color"]), Color("FFE100"))
	var sec_col := PaletteScript.parse_hex(str(cfg["secondary_color"]), Color("00E5FF"))
	var front_col := PaletteScript.parse_hex(str(cfg["front_color"]), Color("00E5FF"))
	var rear_col := PaletteScript.parse_hex(str(cfg["rear_color"]), Color("FF2E91"))
	var zones_cfg: Dictionary = cfg["zones"]

	# Update every strip mesh inside WorkshopLEDRig
	for child in existing_rig.get_children():
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		var zid := str(mi.get_meta("led_zone", "arms"))
		var zc: Dictionary = zones_cfg.get(zid, {"enabled": true, "color": "#FFE100"})
		var zone_on := master_on and bool(zc.get("enabled", true))
		mi.visible = zone_on
		mi.set_meta("workshop_led_disabled", not zone_on)
		if not zone_on:
			continue

		var is_rear := bool(mi.get_meta("led_is_rear", false))
		var phase := float(mi.get_meta("led_phase", 0.0))
		var p_flag := float(mi.get_meta("led_pair", 0.0))

		var z_prim := prim_col
		var z_sec := sec_col
		if fr_split:
			z_prim = rear_col if is_rear else front_col
			z_sec = front_col if is_rear else rear_col
		elif not sync_all:
			z_prim = PaletteScript.parse_hex(str(zc.get("color", "#FFE100")), prim_col)

		var smat := mi.material_override as ShaderMaterial
		if smat == null or smat.shader != LED_SHADER:
			smat = ShaderMaterial.new()
			smat.shader = LED_SHADER
			mi.material_override = smat

		smat.set_shader_parameter("led_enabled", 1.0)
		smat.set_shader_parameter("primary_color", z_prim)
		smat.set_shader_parameter("secondary_color", z_sec)
		smat.set_shader_parameter("brightness", brightness)
		smat.set_shader_parameter("anim_mode", mode_code)
		smat.set_shader_parameter("anim_speed", speed)
		smat.set_shader_parameter("phase_offset", phase)
		smat.set_shader_parameter("pair_flag", p_flag)
		smat.set_shader_parameter("quality_tier", clampi(quality_level, 0, 2))

	# Also sync native GLB LED meshes (`Uman_Freestyle_5_led`, `ArmLED_*`, etc.)
	_apply_to_native_leds(model, classification, cfg, quality_level)


static func _apply_to_native_leds(model: Node3D, classification: Dictionary,
		cfg: Dictionary, quality_level: int) -> void:
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	if not zmap.has("leds"):
		return
	var orig_map: Dictionary = model.get_meta("workshop_native_led_orig", {})
	var master_on := bool(cfg["enabled"])
	var arms_on := master_on and bool((cfg["zones"]["arms"] as Dictionary).get("enabled", true))
	var mode_code := get_mode_code(str(cfg["mode"]))
	var prim := PaletteScript.parse_hex(str(cfg["primary_color"]), Color("FFE100"))
	var sec := PaletteScript.parse_hex(str(cfg["secondary_color"]), Color("00E5FF"))
	if bool(cfg["front_rear_split"]):
		prim = PaletteScript.parse_hex(str(cfg["front_color"]), prim)
		sec = PaletteScript.parse_hex(str(cfg["rear_color"]), sec)
	elif not bool(cfg["sync_zones"]):
		prim = PaletteScript.parse_hex(str((cfg["zones"]["arms"] as Dictionary).get("color", "#FFE100")), prim)

	for raw_mi in zmap["leds"]:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		if not orig_map.has(mi.get_instance_id()):
			orig_map[mi.get_instance_id()] = mi.material_override
		var smat := mi.material_override as ShaderMaterial
		if smat == null or smat.shader != LED_SHADER:
			smat = ShaderMaterial.new()
			smat.shader = LED_SHADER
			mi.material_override = smat
		smat.set_shader_parameter("led_enabled", 1.0 if arms_on else 0.0)
		smat.set_shader_parameter("primary_color", prim)
		smat.set_shader_parameter("secondary_color", sec)
		smat.set_shader_parameter("brightness", float(cfg["brightness"]))
		smat.set_shader_parameter("anim_mode", mode_code)
		smat.set_shader_parameter("anim_speed", float(cfg["speed"]))
		smat.set_shader_parameter("phase_offset", 0.5)
		smat.set_shader_parameter("pair_flag", 0.0)
		smat.set_shader_parameter("quality_tier", clampi(quality_level, 0, 2))
	model.set_meta("workshop_native_led_orig", orig_map)


static func _restore_native_leds(model: Node3D, classification: Dictionary) -> void:
	if not model.has_meta("workshop_native_led_orig"):
		return
	var orig_map: Dictionary = model.get_meta("workshop_native_led_orig", {})
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	for raw_mi in zmap.get("leds", []):
		var mi := raw_mi as MeshInstance3D
		if mi != null and is_instance_valid(mi) and orig_map.has(mi.get_instance_id()):
			mi.material_override = orig_map[mi.get_instance_id()] as Material


static func _build_led_rig(model: Node3D, hardpoints: Dictionary) -> Node3D:
	var rig := Node3D.new()
	rig.name = RIG_NODE_NAME
	var yaw_off := float(hardpoints.get("yaw_offset", 0.0))
	if absf(yaw_off) > 0.001:
		rig.rotation.y = -yaw_off
	model.add_child(rig)
	_populate_led_meshes(rig, hardpoints)
	return rig


static func _reposition_led_rig(rig: Node3D, hardpoints: Dictionary) -> void:
	var yaw_off := float(hardpoints.get("yaw_offset", 0.0))
	rig.rotation.y = -yaw_off if absf(yaw_off) > 0.001 else 0.0
	var sig := str(hardpoints.get("frame_sig", ""))
	if str(rig.get_meta("frame_sig", "")) == sig and rig.get_child_count() > 0:
		return
	for ch in rig.get_children():
		rig.remove_child(ch)
		ch.queue_free()
	_populate_led_meshes(rig, hardpoints)


static func _populate_led_meshes(rig: Node3D, hardpoints: Dictionary) -> void:
	rig.set_meta("frame_sig", str(hardpoints.get("frame_sig", "")))
	var span := maxf(float(hardpoints.get("span", 0.22)), 0.10)
	var frame_y := float(hardpoints.get("frame_mid_y", 0.012))
	var belly_y := float(hardpoints.get("belly_y", 0.002))
	var top_y := float(hardpoints.get("deck_top_y", 0.026))
	var cam_pos: Vector3 = hardpoints.get("cam_pos", Vector3(0.0, 0.032, -span * 0.30))
	var rear_z := float(hardpoints.get("rear_z", span * 0.28))
	var front_z := float(hardpoints.get("front_z", -span * 0.28))
	var motors: Array = hardpoints.get("motors", [])

	var strip_t := clampf(span * 0.018, 0.0024, 0.018)

	# 1. FRONT LEDs — sleek curved nose brow bar beneath/beside FPV camera
	var front_bar := _make_strip_mesh(Vector3(clampf(span * 0.16, 0.024, 0.22), strip_t, strip_t * 1.15))
	_add_led_node(rig, "LED_FrontBar", front_bar,
			Vector3(0.0, clampf(cam_pos.y - span * 0.055, frame_y, top_y), front_z - strip_t),
			Vector3.ZERO, "front", false, 0.0, 0.0)

	# 2. REAR LEDs — high-visibility freestyle tail race bar
	var rear_bar := _make_strip_mesh(Vector3(clampf(span * 0.18, 0.026, 0.24), strip_t * 1.15, strip_t * 1.25))
	_add_led_node(rig, "LED_RearBar", rear_bar,
			Vector3(0.0, frame_y + strip_t * 1.2, rear_z + strip_t),
			Vector3.ZERO, "rear", true, PI, 1.0)

	# 3. ARMS LEDs + 4. MOTOR RING LEDs (matched to exact motor mount coordinates!)
	var idx := 0
	for raw_m in motors:
		var m := raw_m as Dictionary
		var mpos: Vector3 = m.get("active_pos", m.get("orig_pos", Vector3.ZERO))
		var is_rear: bool = not bool(m.get("is_front", true))
		var bell_r: float = maxf(float(m.get("bell_radius", 0.014)), 0.008)
		var phase := float(idx) * (TAU / maxf(float(motors.size()), 1.0))
		var p_flag := 1.0 if is_rear else 0.0

		# Arm strip running along outer underside of the arm from 35% to 82% radial reach
		var arm_start := Vector3(mpos.x * 0.34, mpos.y - strip_t * 0.65, mpos.z * 0.34)
		var arm_end := Vector3(mpos.x * 0.84, mpos.y - strip_t * 0.65, mpos.z * 0.84)
		var arm_vec := arm_end - arm_start
		var arm_len := arm_vec.length()
		if arm_len > 0.012:
			var arm_mesh := _make_strip_mesh(Vector3(strip_t * 1.15, strip_t * 0.85, arm_len))
			var arm_mid := (arm_start + arm_end) * 0.5
			var yaw := atan2(arm_vec.x, arm_vec.z)
			_add_led_node(rig, "LED_Arm_%d" % idx, arm_mesh, arm_mid,
					Vector3(0.0, yaw, 0.0), "arms", is_rear, phase, p_flag)

		# Motor collar LED ring cleanly hugging motor base
		var ring_mesh := _make_led_ring_mesh(bell_r * 1.07, strip_t * 0.65, 20)
		_add_led_node(rig, "LED_MotorRing_%d" % idx, ring_mesh,
				Vector3(mpos.x, mpos.y + strip_t * 0.45, mpos.z),
				Vector3.ZERO, "motors", is_rear, phase + 0.6, p_flag)
		idx += 1

	# 5. UNDERGLOW — clean twin belly diffuser rails on bottom plate
	var ug_len := clampf(span * 0.30, 0.045, 0.42)
	var ug_off_x := clampf(span * 0.075, 0.012, 0.11)
	var ug_mesh := _make_strip_mesh(Vector3(strip_t * 1.3, strip_t * 0.75, ug_len))
	_add_led_node(rig, "LED_Underglow_L", ug_mesh,
			Vector3(-ug_off_x, belly_y - strip_t * 0.25, 0.0),
			Vector3.ZERO, "underglow", false, 0.8, 0.0)
	_add_led_node(rig, "LED_Underglow_R", ug_mesh,
			Vector3(ug_off_x, belly_y - strip_t * 0.25, 0.0),
			Vector3.ZERO, "underglow", true, 3.9, 1.0)

	# 6. STATUS LED — crisp FC telemetry jewel near rear top deck
	var st_mesh := _make_strip_mesh(Vector3(strip_t * 2.2, strip_t * 1.1, strip_t * 1.4))
	_add_led_node(rig, "LED_StatusFC", st_mesh,
			Vector3(0.0, top_y + strip_t * 0.4, rear_z * 0.72),
			Vector3.ZERO, "status", true, 1.5, 1.0)


static func _add_led_node(parent: Node3D, node_name: String, mesh: Mesh,
		pos: Vector3, rot: Vector3, zone_id: String, is_rear: bool,
		phase: float, pair_flag: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("led_zone", zone_id)
	mi.set_meta("led_is_rear", is_rear)
	mi.set_meta("led_phase", phase)
	mi.set_meta("led_pair", pair_flag)
	parent.add_child(mi)


static func _make_strip_mesh(sz: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = sz
	return bm


static func _make_led_ring_mesh(radius: float, tube_r: float, segs: int = 20) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_segs := 6
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		for j in range(ring_segs):
			var b0 := TAU * float(j) / float(ring_segs)
			var b1 := TAU * float(j + 1) / float(ring_segs)
			var p00 := _torus_pt(radius, tube_r, a0, b0)
			var p10 := _torus_pt(radius, tube_r, a1, b0)
			var p11 := _torus_pt(radius, tube_r, a1, b1)
			var p01 := _torus_pt(radius, tube_r, a0, b1)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


static func _torus_pt(r: float, tr: float, a: float, b: float) -> Vector3:
	var rr := r + tr * cos(b)
	return Vector3(cos(a) * rr, sin(b) * tr, sin(a) * rr)
