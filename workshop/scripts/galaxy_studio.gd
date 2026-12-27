extends Node3D

## Dedicated, static Galaxy exhibit. Uses the Blender meshes without runtime add-ons.
const Model = preload("res://Assets/UmanFPV/drones/Freestyle5Galaxy.glb")
const Finish = preload("res://workshop/shaders/galaxy_finish.gdshader")
const Stage = preload("res://workshop/shaders/galaxy_stage.gdshader")
const SkyBoxes = preload("res://workshop/shaders/galaxy_softboxes.gdshader")
const PRINTS := ["Galaxy","Panel","Cap","Blade","Carbon","Iris"]
const UNIT := .004
const FLOOR := -33.5 * UNIT
var camera := Camera3D.new()
var drone: Node3D
var assigned := 0

func _ready() -> void:
	drone = Model.instantiate()
	drone.scale = Vector3.ONE*4.
	add_child(drone)
	for mesh: MeshInstance3D in drone.find_children("*","MeshInstance3D",true,false):
		var kind := PRINTS.find(String(mesh.name))
		if kind<0:
			continue
		var finish := ShaderMaterial.new()
		finish.shader = Finish
		finish.set_shader_parameter("kind",kind)
		mesh.material_override = finish
		assigned += 1
	_platform()
	_lights()
	add_child(camera)
	camera.environment = _environment()
	camera.near = .08
	camera.far = 14.
	# Match the four projected rotor centres in the 1344 x 756 reference.
	var az := deg_to_rad(43.76)
	var elevation := deg_to_rad(26.45)
	var focus := Vector3(sin(az),0,cos(az))
	var distance := 456.
	var focal_px := distance*4.12
	camera.position = distance*UNIT*(cos(elevation)*focus+sin(elevation)*Vector3.UP)
	camera.fov = rad_to_deg(2.*atan(378./focal_px))
	camera.look_at(Vector3.ZERO)
	camera.rotate_object_local(Vector3.RIGHT,-atan(57./focal_px))
	camera.make_current()

func _environment() -> Environment:
	var e := Environment.new()
	var sky := Sky.new()
	var shader := ShaderMaterial.new()
	shader.shader = SkyBoxes
	sky.sky_material = shader
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.sky = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("121620")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = .46
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = .89
	e.tonemap_white = 5.
	e.ssao_enabled = RenderingServer.get_current_rendering_method()=="forward_plus"
	e.ssao_radius = .087
	e.ssao_intensity = 3.8
	e.ssao_power = 1.85
	e.ssao_light_affect = .78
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
	var surface := ShaderMaterial.new()
	surface.shader = Stage
	deck.material_override = surface
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deck)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18,18)
	floor_mesh.mesh = plane
	floor_mesh.position.y = FLOOR-.027
	var matte := StandardMaterial3D.new()
	matte.albedo_color = Color("171b21")
	matte.roughness = .91
	matte.metallic_specular = .14
	floor_mesh.material_override = matte
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)

func _lights() -> void:
	var key := _light(Vector3(-.36,1.,-.18),"f0f5ff",1.29)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 2.95
	key.shadow_opacity = .62
	key.shadow_blur = 3.8
	key.shadow_normal_bias = .62
	key.shadow_bias = .014
	_light(Vector3(.44,.62,1.),"c7d8f4",.47)
	_light(Vector3(-1.,.22,.16),"68e6ff",1.14)
	_light(Vector3(.33,.27,-1.),"c596ff",1.26)

func _light(dir: Vector3, hue: String, power: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	add_child(light)
	light.look_at(-dir.normalized())
	light.light_color = Color(hue)
	light.light_energy = power
	return light
