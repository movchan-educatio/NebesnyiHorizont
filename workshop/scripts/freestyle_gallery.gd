extends CanvasLayer

## Static catalogue. No saved configuration, runtime assemblies or model scripts.
const Studio = preload("res://workshop/scenes/workshop_environment.tscn")
const Enamel = preload("res://workshop/shaders/freestyle_enamel.gdshader")
const Crystal = preload("res://workshop/shaders/freestyle_crystal.gdshader")
const Lens = preload("res://workshop/shaders/workshop_lens_optics.gdshader")
const SIZES := [3, 5, 7]
const NAMES := ["Factory", "Galaxy", "Crystal", "Abyss", "Violet Storm"]
const FINISH_IDS := ["factory", "galaxy", "crystal", "abyss", "violet_storm"]
const ACCENTS := ["ffa453", "839aff", "d2e2eb", "33f6e2", "bb63ff"]
const PANELS := {"accent":0, "battery":1, "carbon":2, "dark":4, "camera_housing":4, "strap":3, "antenna_cap":5, "antenna_mast":4, "landing_pad":4, "duct":6}

var view := SubViewport.new()
var studio
var podium: MeshInstance3D
var english := false
var tiles: Array[Button] = []
var sizes: Array[Button] = []
var model: Node3D
var camera := Camera3D.new()
var panels: Dictionary = {}
var neutral_parts: Array[MeshInstance3D] = []
var neutral_orig_mats: Dictionary = {}
var neutral_sleeve_mat: StandardMaterial3D
var finishes: Dictionary = {}
var current := 0
var size_id := 5
var five: Node3D
var _closing := false
var _dragging := false
var _touches := {}
var _pinch_dist := 0.0
var _std_yaw := 0.61
var _std_pitch := 0.44
var _std_dist := 2.20
var _std_target := Vector3(-0.049, -0.082, 0.0)
var _picture: TextureRect

static func launcher(inches: int, en: bool, finish_id := "") -> Button:
	var button := Button.new()
	button.name = "FreestyleGallery"
	button.text = "Freestyle  /  Studio gallery" if en else "Freestyle  /  Студійна галерея"
	button.tooltip_text = "Preview only. Your build stays unchanged." if en else "Лише перегляд. Поточна збірка не зміниться."
	button.set_meta("finish_id", finish_id)
	button.pressed.connect(func():
		if button.has_node("Exhibition"):
			return
		var active_finish := str(button.get_meta("finish_id", finish_id))
		var gallery = new()
		gallery.name = "Exhibition"
		gallery.size_id = inches
		gallery.current = maxi(0, FINISH_IDS.find(active_finish))
		gallery.english = en
		button.add_child(gallery)
		gallery.tree_exited.connect(button.grab_focus,CONNECT_DEFERRED)
	)
	return button

func _ready() -> void:
	layer = 96
	view.size = Vector2i(1600,1000)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X if QualityManager.is_mobile_renderer() else Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	studio = Studio.instantiate()
	view.add_child(studio)
	studio.set_environment_style("studio",false,false)
	studio.set_lighting_mode("STUDIO")
	podium = studio.get_node("StudioTurntable")
	studio.get_node("KeyLight").light_energy = 1.06
	studio.get_node("FillLight").light_energy = .38
	studio.get_node("RimLight").light_energy = .94
	var lighting: Environment = studio.get_node("WorldEnvironment").environment
	lighting.tonemap_exposure = .84
	lighting.sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC if QualityManager.is_mobile_renderer() else Sky.PROCESS_MODE_QUALITY
	view.add_child(camera)
	camera.fov = 27.
	camera.near = .015
	camera.far = 20.
	neutral_sleeve_mat = StandardMaterial3D.new()
	neutral_sleeve_mat.albedo_color = Color("222326")
	neutral_sleeve_mat.roughness = 0.68
	_build_controls()
	load_exhibit(size_id)
	# Warm up studio reflections cleanly without overlapping post-draw coroutines.
	_warmup_frames()

func _exit_tree() -> void:
	_closing = true
	if is_instance_valid(_picture):
		_picture.texture = null
	if is_instance_valid(camera):
		camera.environment = null
	if is_instance_valid(five):
		if five.get("camera") is Camera3D and is_instance_valid(five.camera):
			five.camera.environment = null
		five.finishes.clear()
		five.glass.clear()
		five.shells.clear()
		five.kits.clear()
	panels.clear()
	neutral_parts.clear()
	neutral_orig_mats.clear()
	finishes.clear()
	if is_instance_valid(view):
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _warmup_frames() -> void:
	for _i in 3:
		if _closing or not is_inside_tree():
			return
		_request_redraw()
		await get_tree().process_frame

func load_exhibit(inches: int) -> void:
	if inches not in SIZES:
		return
	if inches == 5:
		size_id = inches
		panels.clear()
		neutral_parts.clear()
		neutral_orig_mats.clear()
		finishes.clear()
		if model:
			model.free()
			model = null
		studio.hide()
		view.size = Vector2i(1600,900)
		if not five:
			five = load("res://workshop/scripts/galaxy_studio.gd").new()
			view.add_child(five)
		five.reset_camera()
		select_finish(current)
		return
	var prefix := "Uman_Freestyle_%d" % inches
	var scene := load("res://Assets/UmanFPV/drones/%s.glb" % prefix) as PackedScene
	if not scene:
		return
	if five:
		five.free()
		five = null
		studio.show()
		camera.make_current()
		view.size = Vector2i(1600,1000)
	size_id = inches
	panels.clear()
	neutral_parts.clear()
	neutral_orig_mats.clear()
	finishes.clear()
	if model:
		model.free()
	model = scene.instantiate() as Node3D
	view.add_child(model)
	var idx := 10 if inches == 3 else 12
	model.set_meta("preset_index", idx)
	preload("res://workshop/scripts/freestyle_display.gd").prepare(model, idx)
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	var bounds := AABB()
	for mi: MeshInstance3D in meshes:
		var box := mi.global_transform*mi.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	# Frame the complete exhibit, using a single uniform display scale.
	var factor := 1.05/maxf(bounds.size.x,bounds.size.z)
	model.scale *= factor
	model.position -= bounds.get_center()*factor
	bounds = AABB(-bounds.size*factor*.5,bounds.size*factor)
	studio.fit_floor_to_bounds(bounds)
	studio.set_design(preload("res://workshop/resources/drone_preset_definition.gd").build_configuration("factory",idx),model)
	var contacts := PackedVector4Array()
	var r: float = podium.scale.x
	for mi: MeshInstance3D in meshes:
		var key := String(mi.name)
		var part := key.trim_prefix(prefix+"_")
		if part in PANELS:
			panels[mi] = PANELS[part]
		elif key.begins_with("Upgrade_U%d_Strap" % inches) and not key.ends_with("Buckle"):
			panels[mi] = 3
		elif key in ["Upgrade_U%d_AntMount" % inches, "Upgrade_U%d_VTXCap" % inches]:
			panels[mi] = 5
		elif key in ["Upgrade_U%d_XT60" % inches, prefix + "_wire"]:
			neutral_parts.append(mi)
			neutral_orig_mats[mi] = mi.material_override
		elif key.begins_with("propeller_"):
			panels[mi] = 5 if key.ends_with("_tips") else 4
		elif part == "lens":
			var optics := ShaderMaterial.new()
			optics.shader = Lens
			optics.set_shader_parameter("lens_center",mi.get_aabb().get_center())
			optics.set_shader_parameter("lens_half",mi.get_aabb().size*.5)
			mi.material_override = optics
		elif key.begins_with("motor_") and key.ends_with("_bell"):
			var p := (mi.global_transform*mi.get_aabb()).get_center()
			contacts.append(Vector4(p.x/r,p.z/r,.86,62.))
	if contacts.size()==4:
		podium.material_override.set_shader_parameter("supports",contacts)
	finishes[0] = {}
	for mi: MeshInstance3D in panels:
		finishes[0][mi] = mi.material_override
	_reset_std_camera()
	select_finish(current)

func _reset_std_camera() -> void:
	var shot: Vector4 = preload("res://workshop/scripts/workshop_camera.gd").PORTRAITS[model.get_meta("preset_index")]
	camera.fov = shot.x
	_std_yaw = PI - shot.z
	_std_pitch = shot.w
	_std_dist = 1.96 * shot.y
	_std_target = Vector3(0, -0.06, 0)
	_apply_std_camera()

func _apply_std_camera() -> void:
	var dir := Vector3(sin(_std_yaw) * cos(_std_pitch), sin(_std_pitch), cos(_std_yaw) * cos(_std_pitch))
	camera.position = _std_target + dir * _std_dist
	camera.look_at(_std_target, Vector3.UP)

func _reset_view() -> void:
	if five:
		five.reset_camera()
	else:
		_reset_std_camera()
	_request_redraw()

func select_finish(index: int) -> void:
	if index < 0 or index >= NAMES.size():
		return
	current = index
	if five:
		five.select_finish(index)
	else:
		_apply_standard_finish(index)
	for i in NAMES.size():
		tiles[i].set_pressed_no_signal(i==index)
	for i in SIZES.size():
		sizes[i].set_pressed_no_signal(SIZES[i]==size_id)
	_request_redraw()

func _apply_standard_finish(index: int) -> void:
	var tint := Color(ACCENTS[index])
	if not finishes.has(index):
		finishes[index] = _make_finish(index,tint)
	for mi: MeshInstance3D in panels:
		mi.material_override = finishes[index][mi]
	for mi: MeshInstance3D in neutral_parts:
		if is_instance_valid(mi):
			mi.material_override = neutral_orig_mats.get(mi, null) if index == 0 else neutral_sleeve_mat
	var deck := podium.material_override as ShaderMaterial
	deck.set_shader_parameter("power",.0 if index == 0 else .55)
	deck.set_shader_parameter("ticks",true)
	deck.set_shader_parameter("accent",tint)
	var rim: DirectionalLight3D = studio.get_node("RimLight")
	rim.light_color = Color.WHITE.lerp(tint,.45)

func _make_finish(index: int, tint: Color) -> Dictionary:
	# Reuse the same material RIDs on return so coincident edges retain draw order.
	var result := {}
	var shared := {}
	for mi: MeshInstance3D in panels:
		var kind: int = panels[mi]
		if String(mi.name).begins_with("propeller_"):
			var blade := ShaderMaterial.new()
			blade.shader = preload("res://workshop/shaders/translucent_surface.gdshader")
			blade.render_priority = 2
			blade.set_shader_parameter("freestyle", true)
			blade.set_shader_parameter("finish_id", [0,13,16,14,15][index])
			blade.set_shader_parameter("finish_zone", 8)
			blade.set_shader_parameter("part_center", mi.get_aabb().get_center())
			blade.set_shader_parameter("part_extent", mi.get_aabb().size * 0.5)
			blade.set_shader_parameter("finish_mask", preload("res://workshop/scripts/workshop_texture_library.gd").get_finish_mask())
			result[mi] = blade
			continue
		if kind in [4,5] and shared.has(kind):
			result[mi] = shared[kind]
			continue
		var mat := ShaderMaterial.new()
		var clear := index==2 and kind in [0,1,2,6]
		mat.shader = Crystal if clear else Enamel
		var box := mi.global_transform*mi.get_aabb()
		mat.set_shader_parameter("center",box.get_center())
		mat.set_shader_parameter("extent",(box.size*.5).max(Vector3.ONE*.0001))
		if clear:
			mat.set_shader_parameter("curved",kind==6)
		else:
			mat.set_shader_parameter("surface_kind",kind)
			mat.set_shader_parameter("edition",index)
			mat.set_shader_parameter("accent",tint)
		result[mi] = mat
		shared[kind] = mat
	return result

func _request_redraw() -> void:
	if _closing or not is_instance_valid(view):
		return
	# UPDATE_ONCE disables itself after drawing. An explicit process-frame
	# reset can cancel a selection made after the previous draw.
	view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _redraw() -> void:
	_request_redraw()

func _build_controls() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("101317")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture = TextureRect.new()
	_picture.texture = view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture.gui_input.connect(_on_picture_gui_input)
	backdrop.add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var header := HBoxContainer.new()
	backdrop.add_child(header)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE,Control.PRESET_MODE_MINSIZE,16)
	header.add_theme_constant_override("separation",8)
	var label := Label.new()
	label.text = "FREESTYLE   /   " + ("STUDIO PREVIEW" if english else "СТУДІЙНИЙ ПЕРЕГЛЯД")
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",Color("c0cbd6"))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	header.add_child(label)
	var reset_btn := _tile("Reset" if english else "Ракурс", Color("9cb0c4"))
	reset_btn.name = "ResetView"
	reset_btn.toggle_mode = false
	reset_btn.pressed.connect(_reset_view)
	header.add_child(reset_btn)
	for inches in SIZES:
		var b := _tile(str(inches)+"″",Color("c9d9ea"))
		b.name = "Size%d" % inches
		b.custom_minimum_size.x = 52
		b.pressed.connect(load_exhibit.bind(inches))
		header.add_child(b)
		sizes.append(b)
	var close := _tile("Close" if english else "Закрити",Color.WHITE)
	close.name = "Close"
	close.toggle_mode = false
	close.pressed.connect(queue_free)
	header.add_child(close)

	var bottom_box := VBoxContainer.new()
	bottom_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_box.add_theme_constant_override("separation", 6)
	bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(bottom_box)
	bottom_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE,Control.PRESET_MODE_MINSIZE,14)

	var hint := Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "Drag to orbit 360°  •  Scroll / Pinch to zoom  •  Double-click to reset" if english \
		else "Перетягуйте для огляду 360°  •  Колесо / Pinch — масштаб  •  Подвійний клік — скинути"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("8090a3"))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_box.add_child(hint)

	var footer := HFlowContainer.new()
	footer.alignment = FlowContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("h_separation",8)
	bottom_box.add_child(footer)
	for i in NAMES.size():
		var b := _tile(NAMES[i],Color(ACCENTS[i]))
		b.name = "Finish%d" % i
		b.pressed.connect(select_finish.bind(i))
		footer.add_child(b)
		tiles.append(b)
	tiles[0].grab_focus()

func _on_picture_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.double_click:
				_reset_view()
				return
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom(0.90)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom(1.11)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_apply_orbit(mm.relative.x * 0.0068, mm.relative.y * 0.0052)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 2:
				var pts := _touches.values()
				_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
		else:
			_touches.erase(st.index)
			_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 1:
			_apply_orbit(sd.relative.x * 0.0075, sd.relative.y * 0.0058)
		elif _touches.size() == 2:
			var pts := _touches.values()
			var d := (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if _pinch_dist > 10.0 and d > 10.0:
				_apply_zoom(_pinch_dist / d)
			_pinch_dist = d

func _apply_orbit(dyaw: float, dpitch: float) -> void:
	if five:
		five.orbit_camera(dyaw, dpitch)
	else:
		_std_yaw -= dyaw
		_std_pitch = clampf(_std_pitch + dpitch, deg_to_rad(6.0), deg_to_rad(78.0))
		_apply_std_camera()
	_request_redraw()

func _apply_zoom(factor: float) -> void:
	if five:
		five.zoom_camera(factor)
	else:
		_std_dist = clampf(_std_dist * factor, 1.25, 3.40)
		_apply_std_camera()
	_request_redraw()

func _tile(title: String, tint: Color) -> Button:
	var b := Button.new()
	b.text = title
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(98,44)
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_color_override("font_color",tint)
	b.add_theme_color_override("font_pressed_color",Color("0c1018"))
	b.add_theme_color_override("font_hover_pressed_color",Color("0c1018"))
	for state in ["normal","hover","pressed","hover_pressed","focus"]:
		var skin := StyleBoxFlat.new()
		skin.set_corner_radius_all(7)
		skin.content_margin_left = 14
		skin.content_margin_right = 14
		skin.bg_color = tint if state.ends_with("pressed") else Color("141922")
		skin.border_color = tint if state=="hover" else tint.darkened(.58)
		skin.set_border_width_all(1)
		if state=="focus":
			skin.draw_center = false
			skin.border_color = Color.WHITE
			skin.set_expand_margin_all(2.)
		b.add_theme_stylebox_override(state,skin)
	return b

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
	elif event is InputEventKey and event.keycode not in [KEY_TAB,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_SPACE,KEY_ENTER]:
		get_viewport().set_input_as_handled()
