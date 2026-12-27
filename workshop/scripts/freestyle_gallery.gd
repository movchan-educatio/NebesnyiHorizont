extends CanvasLayer

## Static catalogue. No saved configuration, runtime assemblies or model scripts.
const Studio = preload("res://workshop/scenes/workshop_environment.tscn")
const Enamel = preload("res://workshop/shaders/freestyle_enamel.gdshader")
const Crystal = preload("res://workshop/shaders/freestyle_crystal.gdshader")
const Lens = preload("res://workshop/shaders/workshop_lens_optics.gdshader")
const StudioFive = preload("res://workshop/scripts/freestyle_five.gd")
const SIZES := [3, 5, 7]
const NAMES := ["Factory", "Galaxy", "Crystal", "Abyss", "Violet Storm"]
const ACCENTS := ["ffa453", "839aff", "d2e2eb", "33f6e2", "bb63ff"]
const PANELS := {"accent":0, "battery":1, "carbon":2, "dark":4, "duct":6}

var view := SubViewport.new()
var studio
var podium: MeshInstance3D
var english := false
var tiles: Array[Button] = []
var sizes: Array[Button] = []
var model: Node3D
var camera := Camera3D.new()
var panels: Dictionary = {}
var finishes: Dictionary = {}
var current := 0
var size_id := 5
var five: StudioFive
var galaxy: Node3D

static func launcher(inches: int, en: bool) -> Button:
	var button := Button.new()
	button.name = "FreestyleGallery"
	button.text = "Freestyle  /  Studio gallery" if en else "Freestyle  /  Студійна галерея"
	button.tooltip_text = "Preview only. Your build stays unchanged." if en else "Лише перегляд. Поточна збірка не зміниться."
	button.pressed.connect(func():
		if button.has_node("Exhibition"):
			return
		var gallery = new()
		gallery.name = "Exhibition"
		gallery.size_id = inches
		gallery.english = en
		button.add_child(gallery)
		gallery.tree_exited.connect(button.grab_focus,CONNECT_DEFERRED)
	)
	return button

func _ready() -> void:
	layer = 96
	view.size = Vector2i(1600,1000)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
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
	lighting.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	view.add_child(camera)
	camera.fov = 27.
	camera.near = .015
	camera.far = 20.
	_build_controls()
	load_exhibit(size_id)
	# Resolve studio reflections and initial shader pipelines before sleeping.
	for frame in 3:
		await RenderingServer.frame_post_draw
		_redraw()

func load_exhibit(inches: int) -> void:
	if inches not in SIZES:
		return
	var prefix := "Uman_Freestyle_%d" % inches
	var scene := load("res://Assets/UmanFPV/drones/%s.glb" % prefix) as PackedScene
	if not scene:
		return
	size_id = inches
	panels.clear()
	finishes.clear()
	if model:
		model.free()
	model = scene.instantiate() as Node3D
	view.add_child(model)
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
	five = null
	if inches == 5:
		podium.scale *= 1.16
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
	camera.fov = 27.
	camera.position = Vector3(.59,.51,-.85).normalized()*2.20
	camera.look_at(Vector3(-.049,-.102 if inches==3 else -.082,0.))
	var key: DirectionalLight3D = studio.get_node("KeyLight")
	var light: Environment = studio.get_node("WorldEnvironment").environment
	key.rotation_degrees = Vector3(-48,-123,0) if inches==5 else Vector3(-42,36,0)
	key.light_energy = 1.35 if inches==5 else 1.06
	key.shadow_opacity = .72 if inches==5 else .55
	light.ssao_enabled = inches==5 and RenderingServer.get_current_rendering_method()=="forward_plus"
	if inches == 5:
		light.ssao_radius = .106
		light.ssao_intensity = 4.
		light.ssao_power = 2.1
		light.ssao_detail = 1.2
		light.ssao_light_affect = .83
		five = StudioFive.new()
		five.build(model,meshes,panels)
		var target := five.origin-Vector3.UP*.024
		camera.fov = 16.
		camera.position = target+Vector3(-.53,.539,-.85).normalized()*3.22
		camera.look_at(target)
	select_finish(current)

func select_finish(index: int) -> void:
	if index < 0 or index >= NAMES.size():
		return
	current = index
	# Load the high-detail GLB only when this particular exhibit is selected.
	var show_galaxy := size_id == 5 and index == 1
	if show_galaxy and not galaxy:
		galaxy = load("res://workshop/scripts/galaxy_studio.gd").new()
		view.add_child(galaxy)
	elif not show_galaxy and galaxy:
		galaxy.free()
		galaxy = null
		camera.make_current()
	model.visible = not show_galaxy
	studio.visible = not show_galaxy
	if not show_galaxy:
		_apply_standard_finish(index)
	for i in NAMES.size():
		tiles[i].set_pressed_no_signal(i==index)
	for i in SIZES.size():
		sizes[i].set_pressed_no_signal(SIZES[i]==size_id)
	_redraw()

func _apply_standard_finish(index: int) -> void:
	var tint := Color(ACCENTS[index])
	if five:
		five.apply(index,tint)
	if not finishes.has(index):
		finishes[index] = _make_finish(index,tint)
	for mi: MeshInstance3D in panels:
		mi.material_override = finishes[index][mi]
	var deck := podium.material_override as ShaderMaterial
	deck.set_shader_parameter("studio_five",five!=null)
	deck.set_shader_parameter("power",.82 if five else .69)
	deck.set_shader_parameter("ticks",true)
	deck.set_shader_parameter("accent",tint)
	var rim: DirectionalLight3D = studio.get_node("RimLight")
	rim.light_color = Color.WHITE.lerp(tint,.57 if five else .45)
	rim.rotation_degrees = Vector3(-17,67,0) if five else Vector3(-16,-148,0)
	rim.light_energy = 1.43 if five else .94

func _make_finish(index: int, tint: Color) -> Dictionary:
	# Reuse the same material RIDs on return so coincident edges retain draw order.
	var result := {}
	var shared := {}
	for mi: MeshInstance3D in panels:
		var kind: int = panels[mi]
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

func _redraw() -> void:
	# The rendering server consumes UPDATE_ONCE but the local property can
	# retain that value. Keep it explicitly idle between gallery selections.
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if is_instance_valid(view):
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _build_controls() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("101317")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backdrop.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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

	var footer := HFlowContainer.new()
	footer.alignment = FlowContainer.ALIGNMENT_CENTER
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.add_theme_constant_override("h_separation",8)
	backdrop.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE,Control.PRESET_MODE_MINSIZE,16)
	for i in NAMES.size():
		var b := _tile(NAMES[i],Color(ACCENTS[i]))
		b.name = "Finish%d" % i
		b.pressed.connect(select_finish.bind(i))
		footer.add_child(b)
		tiles.append(b)
	tiles[0].grab_focus()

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
