extends Node3D

## One static Blender chassis, one set of studio lights and one print library for all five finishes.
const Model = preload("res://Assets/UmanFPV/drones/Freestyle5Galaxy.glb")
const Finish = preload("res://workshop/shaders/galaxy_finish.gdshader")
const Stage = preload("res://workshop/shaders/galaxy_stage.gdshader")
const SkyBoxes = preload("res://workshop/shaders/galaxy_softboxes.gdshader")
const PRINTS := ["Galaxy","Panel","Cap","Blade","Carbon","Iris"]
const Metal = preload("res://workshop/shaders/freestyle_metal.gdshader")
const Glass = preload("res://workshop/shaders/freestyle_optics.gdshader")
const Fittings = preload("res://workshop/scripts/freestyle_five.gd")
const METALS := {
	"Alloy":["525767",.29,.81], "Nickel":["858793",.32,.84],
	"Steel":["bbc1c5",.245,.88], "Edge":["515a61",.37,.72],
	"Clamp":["47414b",.365,.76], "Copper":["cc7345",.305,.83],
	"Teal":["246976",.29,.76], "Brass":["c69a60",.31,.83]
}
const PALETTES := [
	["ffa453","a7c9dd","ffb177"],["98abff","4dcce2","ba86ff"],
	["e8eeff","d3e4ff","f6ddc8"],["47eced","2ef4f6","76f7e9"],
	["9058da","8f67ff","8966d4"]
]
const UNIT := .004
const FLOOR := -33.5 * UNIT
var camera := Camera3D.new()
var drone: Node3D
var finishes := {}
var glass := {}
var shells := {}
var kits := {}
var edition := 0
var surface := ShaderMaterial.new()
var left_strip: DirectionalLight3D
var right_strip: DirectionalLight3D
var _base_az := deg_to_rad(43.76)
var _base_el := deg_to_rad(26.45)
var _base_dist := 456.0
var _cur_az := deg_to_rad(43.76)
var _cur_el := deg_to_rad(26.45)
var _cur_dist := 456.0
var _focal_ratio := 4.12

func _ready() -> void:
	drone = Model.instantiate()
	drone.scale = Vector3.ONE*4.
	add_child(drone)
	for mesh: MeshInstance3D in drone.find_children("*","MeshInstance3D",true,false):
		mesh.layers = 2
		var role := String(mesh.name)
		var kind := PRINTS.find(role)
		var mat: Material = mesh.get_active_material(0)
		if role in METALS:
			var metal := ShaderMaterial.new()
			metal.shader = Metal
			metal.set_shader_parameter("pigment",Color(METALS[role][0]))
			metal.set_shader_parameter("satin",METALS[role][1])
			metal.set_shader_parameter("metallic",METALS[role][2])
			mat = metal
		elif kind>=0:
			mat = _print(kind)
			if kind<4:
				shells[role] = mesh
				for marine in [false,true]:
					var clear := ShaderMaterial.new()
					clear.shader = Glass
					clear.set_shader_parameter("kind",kind)
					clear.set_shader_parameter("marine",marine)
					glass[kind+int(marine)*4] = clear
		finishes[role] = mat
		mesh.material_override = mat
	finishes["Vessel"] = _print(6)
	_platform()
	_lights()
	add_child(camera)
	camera.environment = _environment()
	camera.near = .08
	camera.far = 14.
	reset_camera()
	camera.make_current()

func reset_camera() -> void:
	_cur_az = _base_az
	_cur_el = _base_el
	_cur_dist = _base_dist
	_apply_camera()

func orbit_camera(delta_yaw: float, delta_pitch: float) -> void:
	_cur_az -= delta_yaw
	_cur_el = clampf(_cur_el + delta_pitch, deg_to_rad(6.0), deg_to_rad(78.0))
	_apply_camera()

func zoom_camera(factor: float) -> void:
	_cur_dist = clampf(_cur_dist * factor, 240.0, 680.0)
	_apply_camera()

func _apply_camera() -> void:
	var focus := Vector3(sin(_cur_az), 0.0, cos(_cur_az))
	var focal_px := _base_dist * _focal_ratio
	camera.position = _cur_dist * UNIT * (cos(_cur_el) * focus + sin(_cur_el) * Vector3.UP)
	camera.fov = rad_to_deg(2.0 * atan(378.0 / focal_px))
	camera.look_at(Vector3.ZERO)
	camera.rotate_object_local(Vector3.RIGHT, -atan(57.0 / focal_px))

func _print(kind: int) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = Finish
	finish.set_shader_parameter("kind",kind)
	return finish

func select_finish(index: int) -> void:
	edition = index
	var colors: Array = PALETTES[index]
	surface.set_shader_parameter("ring_tint",Color(colors[0]))
	left_strip.light_color = Color(colors[1])
	right_strip.light_color = Color(colors[2])
	for role in METALS:
		finishes[role].set_shader_parameter("cool",left_strip.light_color)
		finishes[role].set_shader_parameter("warm",right_strip.light_color)
	for role in ["Galaxy","Panel","Cap","Blade","Vessel"]:
		finishes[role].set_shader_parameter("edition",index)
	for role in shells:
		var clear: bool = index==2 or (index==3 and role in ["Cap","Blade"])
		var kind := PRINTS.find(role)
		var mesh: MeshInstance3D = shells[role]
		mesh.material_override = glass[kind+(4 if index==3 else 0)] if clear else finishes[role]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if clear else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if index in [2,3] and not kits.has(index):
		kits[index] = Fittings.new().build(self,index,finishes)
		for mesh: MeshInstance3D in kits[index].get_children():
			mesh.layers = 2
	for id in kits:
		kits[id].visible = id==index

func _environment() -> Environment:
	var e := Environment.new()
	var sky := Sky.new()
	var shader := ShaderMaterial.new()
	shader.shader = SkyBoxes
	sky.sky_material = shader
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC if QualityManager.is_mobile_renderer() else Sky.PROCESS_MODE_QUALITY
	e.sky = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("121620")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = .32
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = .755
	e.tonemap_white = 5.
	e.ssao_enabled = RenderingServer.get_current_rendering_method()=="forward_plus"
	e.ssao_radius = .113
	e.ssao_intensity = 4.45
	e.ssao_power = 2.12
	e.ssao_light_affect = .91
	e.glow_enabled = e.ssao_enabled
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	e.glow_intensity = .24
	e.glow_strength = .88
	e.glow_hdr_threshold = 1.08
	return e

func _platform() -> void:
	var deck := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.top_radius = 164.*UNIT
	disk.bottom_radius = disk.top_radius
	disk.radial_segments = 192
	disk.height = .026
	deck.mesh = disk
	deck.position.y = FLOOR-disk.height*.5
	surface.shader = Stage
	deck.material_override = surface
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deck)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18,18)
	floor_mesh.mesh = plane
	floor_mesh.position.y = FLOOR-.027
	var matte := ShaderMaterial.new()
	matte.shader = Stage
	matte.set_shader_parameter("backdrop",true)
	floor_mesh.material_override = matte
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)

func _lights() -> void:
	var key := _light(Vector3(-.77,1.,.26),"eef6ff",1.04)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 2.95
	key.shadow_opacity = .77
	key.shadow_blur = 3.8
	key.shadow_normal_bias = .62
	key.shadow_bias = .014
	_light(Vector3(.44,.42,1.),"d7ddea",.31)
	# A broad bounce card below the lens reveals the edges of the lower deck.
	var bounce := _light(Vector3(.76,-.39,.87),"9ebad2",.47)
	bounce.light_cull_mask = 2
	bounce.light_specular = .37
	left_strip = _light(Vector3(-1.,.135,.16),"4dcce2",1.26)
	right_strip = _light(Vector3(.33,.16,-1.),"ba86ff",1.02)
	# Leave the deck neutral. Coloured edge lights catch only the airframe.
	left_strip.light_cull_mask = 2
	right_strip.light_cull_mask = 2
	var softbox := SpotLight3D.new()
	add_child(softbox)
	softbox.position = Vector3(-.49,.72,-.6)
	softbox.look_at(Vector3(.07,.0,.04))
	softbox.spot_range = 1.8
	softbox.spot_angle = 37.
	softbox.spot_angle_attenuation = 1.7
	softbox.light_energy = .51
	softbox.light_specular = .34
	softbox.light_color = Color("e6ebfa")

func _light(dir: Vector3, hue: String, power: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	add_child(light)
	light.look_at(-dir.normalized())
	light.light_color = Color(hue)
	light.light_energy = power
	return light
