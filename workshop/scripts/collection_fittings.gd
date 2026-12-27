extends RefCounted

## A single surface per moving parent. Vertices are in the parent's mesh space
## so paint, decals, wear, highlights and exploded transforms stay registered.
const Surface = preload("res://workshop/scripts/airframe_surface.gd")
const META := "workshop_fittings"
const PAINT := 1
const CLAMP := 2
const GUARD := 3
const RIB := 4
const INLAY := 5
const GRIP := 6

var _st := SurfaceTool.new()
var _faces := 0
var _low := false


static func clear(model: Node3D) -> void:
	if not model.has_meta(META):
		return
	for item in model.get_meta(META).nodes:
		if is_instance_valid(item):
			item.get_parent().remove_child(item)
			item.queue_free()
	model.remove_meta(META)


static func sync(model: Node3D, cls: Dictionary, hp: Dictionary, design: String, tier: int, parts: Dictionary) -> void:
	var accs_arr: Array = parts.get("accessories", []) as Array
	var key := "%s|%d|%d|%s|%s|%s|%s|%s" % [
		design, tier, int(hp.get("preset_index", -1)),
		str(hp.get("frame_sig", "")), str(parts.get("camera", "")),
		str(bool(parts.get("cam_customized", false))),
		str(parts.get("battery", "")), ",".join(PackedStringArray(accs_arr))
	]
	var state: Dictionary = model.get_meta(META, {})
	if state.get("key","") == key:
		for item in state.nodes:
			item.material_override = item.get_parent().get_active_material(0)
		return
	clear(model)
	if design.is_empty() or hp.is_empty() or not hp.conventional:
		return
	var nodes := []
	for mi: MeshInstance3D in cls.mesh_to_zone:
		if not mi.visible or not mi.get_active_material(0) is ShaderMaterial:
			continue
		var zone: String = cls.mesh_to_zone[mi]
		var name := String(mi.name)
		var stock: bool = hp.preset_index in [0,10,11,12]
		var pack := zone == "battery" and (name == "ModBattery_Pack" or stock and (name.ends_with("_battery") or name.ends_with("Material_001_0")))
		# Uman v3 GLBs (10/11/12) have authentic CNC arm inlays and curved carbon camera cheeks;
		# keep overlay frame boxes only on legacy Grim-7 (0).
		var frame: bool = hp.preset_index == 0 and zone == "frame" and name.to_lower().contains("carbon") and hp.frame_sig == "frame_stock" and design != "ice" and not "acc_arm_guards" in parts.accessories
		var cage := false
		var cap := stock and name.ends_with("VTXCap") and design == "stealth"
		if not (pack or frame or cage or cap):
			continue
		var mat := mi.get_active_material(0) as ShaderMaterial
		if mat.shader != preload("res://workshop/shaders/customizable_surface.gdshader") and mat.shader != preload("res://workshop/shaders/customizable_surface_2sided.gdshader"):
			continue
		var builder = new()
		builder._st.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder._low = tier == 0
		if pack and design != "ice":
			builder._pack(mi.get_aabb(), design, name == "ModBattery_Pack", hp.preset_index)
		elif cap:
			builder._jewel(mi.get_aabb())
		elif (frame or cage) and design != "ice":
			builder._mounts(model,mi,hp,cage,design)
		if builder._faces == 0:
			continue
		var item := MeshInstance3D.new()
		item.name = "WorkshopFittings"
		item.set_meta("workshop_cosmetic",true)
		item.mesh = builder._st.commit()
		item.material_override = mat
		item.material_overlay = mi.material_overlay
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(item)
		nodes.append(item)
	model.set_meta(META,{"key":key,"nodes":nodes})


func _triangle(a: Vector3, b: Vector3, c: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, kind: int) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.is_zero_approx():
		return
	_st.set_normal(normal)
	# Reserved negative UV2 range distinguishes hardware from imported surfaces.
	_st.set_uv2(Vector2(-40-kind,0))
	_st.set_uv(uv_a)
	_st.add_vertex(a)
	_st.set_uv(uv_c)
	_st.add_vertex(c)
	_st.set_uv(uv_b)
	_st.add_vertex(b)
	_faces += 1


## u and v are half-extents. Their cross product points out of the mounting face.
func _plate(center: Vector3, u: Vector3, v: Vector3, h: float, kind: int, peak := 0.0) -> void:
	var n := u.cross(v).normalized()
	var cut := 0.78
	var ring := [Vector2(-cut,-1),Vector2(cut,-1),Vector2(1,-cut),Vector2(1,cut),
		Vector2(cut,1),Vector2(-cut,1),Vector2(-1,cut),Vector2(-1,-cut)]
	if _low and kind in [RIB, INLAY, GRIP]:
		ring = [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
	var bevel := minf(h*0.46,minf(u.length(),v.length())*0.23)
	var iu := u.limit_length(u.length()-bevel)
	var iv := v.limit_length(v.length()-bevel)
	var apex := center+n*(h+peak)+iu*(0.17 if peak>0 else 0.0)
	for i in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i+1)%ring.size()]
		var p := center+u*a.x+v*a.y
		var q := center+u*b.x+v*b.y
		var r := center+iu*a.x+iv*a.y+n*h
		var s := center+iu*b.x+iv*b.y+n*h
		_triangle(p,q,s,a,b,b,kind)
		_triangle(p,s,r,a,b,a,kind)
		_triangle(r,s,apex,a,b,Vector2.ZERO,kind)


func _pack(box: AABB, design: String, modular: bool, idx: int) -> void:
	var c := box.get_center()
	var x := Vector3.RIGHT*box.size.x*0.5
	var y := Vector3.UP*box.size.y*0.5
	var z := Vector3.BACK*box.size.z*0.5
	var w := box.size.x
	var h := w*0.046
	# Keep the replacement pack's printed label and end caps exposed.
	for side: float in [-1.0,1.0]:
		var wall := c+x*side*0.98
		if design in ["galaxy","abyss","violet_storm","crystal"]:
			for end: float in [-1,1]:
				_plate(wall+z*end*.88,y*.96,z*side*.068,h*.76,GUARD)
		elif design in ["forest","desert","racing_red","royal_gold","cyberpunk","electric_blue","ukraine"]:
			var kind := GRIP if design == "forest" else GUARD
			for end: float in [-1,1]:
				_plate(wall+z*end*0.898,y*0.94,z*side*0.082,h,kind)
				if not modular:
					_plate(c+z*side*0.99+x*end*0.81,x*side*0.14,y*0.90,h,kind)
			if design in ["royal_gold","electric_blue","cyberpunk"]:
				_plate(wall+y*0.82,y*0.046,z*side*0.82,h*0.55,INLAY)
		elif design == "stealth":
			_plate(wall,y*0.92,z*side*0.31,h,PAINT,h*1.28)
			if not modular:
				for end: float in [-1.0,1.0]:
					_plate(wall+z*end*0.765,y*0.91,z*side*0.19,h,PAINT,h*0.86)
				_plate(c+z*side*0.989,x*side*0.96,y*0.94,h,PAINT,h*1.68)
				_plate(c+y*0.98+z*side*0.76,z*0.19,x*0.94,h,PAINT,h)
		elif design == "arctic":
			if not modular:
				_plate(c+z*side*0.992,x*side*0.90,y*0.88,h*0.7,PAINT)
			else:
				for end: float in [-1,1]:
					_plate(wall+z*end*0.89,y*0.92,z*side*0.065,h*0.70,GUARD)
		elif design in ["lava","toxic"]:
			var bar := 0.44 if not modular else 0.51
			# Return the two hoops over the pack, at the existing strap stations.
			var band := 0.18 if idx == 0 else 0.116
			_plate(c+y*0.976+z*side*bar,z*band,x*1.135,h*2.37,GUARD)
			for end: float in [-1,1]:
				_plate(wall+z*end*bar,y*1.092,z*side*band,h*1.98,GUARD)
				_plate(wall+y*end*0.86,z*0.98,-y*side*0.116,h*1.12,RIB)
				_plate(wall+z*end*0.916,y*0.88,z*side*0.08,h*1.16,GUARD)
			if design == "lava":
				for row in 4:
					_plate(wall+y*(row-1.5)*0.32,y*0.075,z*side*0.854,h*1.09,RIB)
			if not modular:
				var nose := c+z*side*0.99
				for edge: float in [-1.0,1.0]:
					_plate(nose+y*edge*0.859,x*side*0.98,y*0.128,h*1.42,GUARD)
					_plate(nose+x*edge*0.856,x*side*0.126,y*0.75,h*1.35,GUARD)
				if design == "lava":
					for col in 5:
						_plate(nose+x*(col-2)*0.249,x*side*0.065,y*0.76,h*1.15,RIB)
				else:
					_plate(nose,x*side*0.75,y*0.75,h,RIB)
					_plate(nose+z*side*0.03,x*side*0.52,y*0.17,h,CLAMP)
		if false and not modular and design in ["stealth","arctic"] and idx == 10:
			_plate(c+y*0.98+z*side*0.44,z*0.115,x,h,GRIP)
	if design == "stealth" and not modular:
		_plate(c+y*0.98,z*0.31,x*0.94,h,PAINT,h*1.1)


func _jewel(box: AABB) -> void:
	var c := box.get_center()
	var e := box.size*0.5
	for i in 6:
		var a := Vector3(sin(i*TAU/6.0),0,cos(i*TAU/6.0))*e*1.28
		var b := Vector3(sin((i+1)*TAU/6.0),0,cos((i+1)*TAU/6.0))*e*1.28
		for side: float in [-1.0,1.0]:
			var tip := Vector3.UP*side*e.y*1.32
			var u := a if side>0 else b
			var v := b if side>0 else a
			var top := tip*0.63
			var p := c+u*0.89+top
			var q := c+v*0.89+top
			_triangle(c+u,c+v,p,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,PAINT)
			_triangle(c+v,q,p,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,PAINT)
			_triangle(p,q,c+tip,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,PAINT)


func _mounts(model: Node3D, mi: MeshInstance3D, hp: Dictionary, cage: bool, design: String) -> void:
	var surface := Surface.new(model,[mi],Transform3D.IDENTITY)
	var up := Vector3.UP*float(hp.span)
	if cage:
		var roof := surface.probe(Vector3(0,0,-0.054)+up,-up*2)
		if roof.is_finite() and roof.y>0.041:
			_plate(roof-Vector3.UP*0.00045,Vector3.BACK*0.009,Vector3.RIGHT*0.015,0.0018,CLAMP,0.002 if design=="stealth" else 0.0)
		for side: float in [-1,1]:
			var ray := Vector3.RIGHT*side*0.05
			var cheek := surface.probe(Vector3(0,0.034,-0.054)+ray,-ray)
			if cheek.is_finite() and absf(cheek.x)>0.012:
				_plate(cheek-0.009*ray,Vector3.UP*0.009,Vector3.BACK*side*0.009,0.0014,GUARD,0.002 if design=="stealth" else 0.0)
		return
	var center := Vector3.ZERO
	for m in hp.motors:
		center += m.active_pos as Vector3
	center /= float(hp.motors.size())
	for m in hp.motors:
		var dir := ((m.active_pos as Vector3)-center)*Vector3(1,0,1)
		var span := dir.length()
		var along := dir.normalized()
		var across := Vector3.UP.cross(along)
		for t: float in [0.46,0.68]:
			var p := center+dir*t
			var hit := surface.probe(p+up,-up*2)
			var bottom := surface.probe(p-up,up*2)
			if not hit.is_finite() or not bottom.is_finite() or hit.y-bottom.y > span*0.10:
				continue
			var gap: float = m.active_pos.y + m.hub_offset-hit.y
			if gap < span*0.078:
				continue
			var at := hit-Vector3.UP*span*0.007
			_plate(at,along*span*0.059,across*span*0.091,span*0.044,CLAMP,span*0.018 if design=="stealth" else 0.0)
