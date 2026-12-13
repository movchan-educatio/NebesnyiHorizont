shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

// Cheap animated water for the river, the marsh channels and the Black Sea.
//
// Two scrolling samples of a seamless noise normal map give an irregular,
// non-repeating ripple field (analytic sine trains produced regular
// corrugated-metal stripes).  The second sample fades out with distance, and
// mipmapping handles the rest of the specular aliasing for free.
//
// Fresnel drives both the colour and the opacity, which keeps the surface dark
// and reflective at grazing angles and transparent when looking straight down.

uniform vec3 deep_color : source_color = vec3(0.035, 0.090, 0.095);
uniform vec3 shallow_color : source_color = vec3(0.110, 0.230, 0.210);
uniform float opacity : hint_range(0.0, 1.0) = 0.88;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ripple_scale = 0.055;
uniform float ripple_speed = 1.0;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.55;
uniform float wave_height = 0.035;
uniform vec3 sky_reflect : source_color = vec3(0.30, 0.47, 0.72);
uniform float sky_amount : hint_range(0.0, 1.0) = 0.55;
uniform float shore_fade : hint_range(0.0, 3.0) = 1.2;
uniform vec3 sun_direction = vec3(-0.45, -0.55, -0.68);
uniform vec3 sun_color : source_color = vec3(1.0, 0.88, 0.68);

varying vec3 v_world;
varying float v_water_depth;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// COLOR.r carries normalized height-above-bed [0..1] = [0..3m] baked by FrontlineTerrain.
	// Uncolored meshes (e.g. open sea / ponds) default COLOR.r to 1.0 (= 3.0 m deep).
	v_water_depth = COLOR.r * 3.0;
	float wave_amp = wave_height * clamp(COLOR.r * 2.5, 0.0, 1.0);
	VERTEX.y += sin(v_world.x * 0.32 + TIME * 0.75) * wave_amp
			+ cos(v_world.z * 0.41 - TIME * 0.6) * wave_amp * 0.7;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * ripple_speed;
	float dist = length(CAMERA_POSITION_WORLD - v_world);
	float near_fade = clamp(1.0 - dist / 140.0, 0.30, 1.0);

	vec2 uv1 = p * ripple_scale + vec2(0.013, 0.006) * t;
	vec2 uv2 = p * ripple_scale * 1.9 - vec2(0.009, 0.015) * t;
	vec3 n1 = texture(ripple_normal, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(ripple_normal, uv2).xyz * 2.0 - 1.0;
	vec2 tilt = (n1.xy + n2.xy * near_fade) * ripple_strength * 0.35;
	// Water surface lies in XZ with world up = +Y; keep normal Y-up for Fresnel & reflections.
	vec3 n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world);
	float ndv = clamp(dot(view_dir, n), 0.0, 1.0);
	// Physical Schlick Fresnel (water IOR ~ 1.333) for crisp grazing sky & sun glint.
	float fresnel = clamp(0.02 + 0.98 * pow(1.0 - ndv, 4.0), 0.0, 1.0);

	// Baked-depth shoal fade & ripple-broken shoreline foam (zero depth-texture TBDR cost).
	float depth_m = max(v_water_depth, 0.0);
	float shore = smoothstep(0.02, max(shore_fade, 0.08), depth_m);
	float rim_fade = smoothstep(0.0, 0.06, depth_m);
	float shallow_damp = smoothstep(0.04, 0.65, depth_m);
	float foam_noise = (n1.x + n2.y) * 0.5;
	float foam_band = (1.0 - smoothstep(0.08, 0.42 + foam_noise * 0.16, depth_m))
			* smoothstep(0.01, 0.09, depth_m);
	float foam_wave = 0.68 + 0.32 * sin(p.x * 1.45 + TIME * 1.35) * cos(p.y * 1.25 - TIME * 1.05);
	float foam = clamp(foam_band * foam_wave, 0.0, 1.0);

	vec3 shoal_tint = mix(shallow_color * vec3(0.96, 0.94, 0.82), deep_color,
			clamp(shore * (0.45 + 0.55 * fresnel), 0.0, 1.0));
	ALBEDO = mix(shoal_tint, vec3(0.72, 0.76, 0.74), foam * 0.55);
	ALPHA = clamp((mix(0.14, opacity, shore) + fresnel * 0.12 * shallow_damp + foam * 0.20) * rim_fade, 0.0, 0.96);
	ROUGHNESS = mix(0.22, 0.055, fresnel * (0.35 + 0.65 * shallow_damp));
	METALLIC = 0.04;
	SPECULAR = mix(0.32, 0.82, fresnel * shallow_damp);

	// Warm horizon / cool zenith approximated reflection along view reflection ray,
	// damped over shallow puddles/shorelines so wetlands never blow out to solid white.
	vec3 refl_dir = reflect(-view_dir, n);
	float sky_up = clamp(refl_dir.y, 0.0, 1.0);
	float horizon_warm = pow(1.0 - sky_up, 2.8);
	vec3 sky_horizon = mix(sky_reflect * 1.08, vec3(0.78, 0.74, 0.66), 0.52);
	vec3 refl_sky = mix(sky_reflect * 0.82, sky_horizon, horizon_warm);
	vec3 half_v = normalize(view_dir + normalize(-sun_direction));
	float sun_glint = pow(max(dot(n, half_v), 0.0), 220.0) * 2.2 * shallow_damp;
	EMISSION = mix(deep_color * 0.02, refl_sky, fresnel) * sky_amount * shore * (0.32 + 0.68 * shallow_damp)
			+ vec3(0.62, 0.67, 0.65) * foam * 0.20
			+ sun_color * sun_glint * shore;
}
