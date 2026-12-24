extends RefCounted

## Keep each map's sky, LUT and sun direction. Lift indirect light on
## backlit surfaces without adding a light or a screen-space pass.
static func apply(env: Environment, location: String) -> void:
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.045
	env.tonemap_white = 6.4
	match location:
		"Airport":
			env.ambient_light_energy = 0.81
			env.adjustment_saturation = 1.02
		"Ruins":
			env.ambient_light_energy = 0.89
			env.adjustment_saturation = 0.96
			env.fog_sun_scatter = 0.32
		"OilRig":
			env.ambient_light_energy = 0.82
			env.tonemap_exposure = 1.02
			env.adjustment_saturation = 1.02
		"Lis":
			env.ambient_light_energy = 1.02
			env.adjustment_saturation = 1.02
			env.fog_aerial_perspective = 0.51
			env.fog_light_color = Color(0.64, 0.73, 0.81)
