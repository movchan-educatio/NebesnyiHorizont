shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

// Mobile-safe PBR river & marsh water shader for Promzona / Plavni (iOS Metal).
// - Zero screen-copy SSR and zero depth-texture fetch (TBDR safe).
// - Dual-scale current ripples blended down smoothly with distance.
// - Rich Fresnel sky + ReflectionProbe reflections & golden morning sun path.
// - Baked bed-depth shoal transition in COLOR.r [0..1] = [0..3 m].

uniform vec3 deep_color : source_color = vec3(0.007, 0.022, 0.030);
uniform vec3 shallow_color : source_color = vec3(0.034, 0.048, 0.032);
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ripple_scale = 0.022;
uniform float ripple_speed = 0.80;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.24;
uniform float wave_height = 0.022;
uniform vec3 sky_reflect_zenith : source_color = vec3(0.14, 0.28, 0.48);
uniform vec3 sky_reflect_horizon : source_color = vec3(0.62, 0.56, 0.48);
uniform float sky_amount : hint_range(0.0, 1.0) = 0.16;
uniform float shore_fade : hint_range(0.0, 3.0) = 1.20;
uniform vec3 sun_direction = vec3(-0.68, -0.41, -0.61);
uniform vec3 sun_color : source_color = vec3(1.0, 0.90, 0.74);
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying float v_water_depth;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_water_depth = COLOR.r * 3.0;
	float wave_amp = wave_height * clamp(COLOR.r * 2.5, 0.0, 1.0);
	VERTEX.y += sin(v_world.x * 0.28 + TIME * 0.72) * wave_amp
			+ cos(v_world.z * 0.37 - TIME * 0.56) * wave_amp * 0.65;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * ripple_speed;
	float dist = length(CAMERA_POSITION_WORLD - v_world);
	float near_fade = clamp(1.0 - dist / 150.0, 0.18, 1.0);

	// Dual-scale scrolling normals biased gently along canal +X current.
	vec2 uv1 = p * ripple_scale + vec2(0.022, 0.005) * t;
	vec2 uv2 = p * ripple_scale * 2.05 + vec2(0.011, -0.014) * t;
	vec3 n1 = texture(ripple_normal, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(ripple_normal, uv2).xyz * 2.0 - 1.0;
	vec2 swell = vec2(
			sin(p.x * 0.09 + p.y * 0.05 + t * 0.48),
			cos(p.x * 0.06 - p.y * 0.11 + t * 0.41)) * 0.055;
	float rain_rip = 1.0 + rain_wetness * 0.35;
	vec2 tilt = ((n1.xy + n2.xy * near_fade) * ripple_strength * 0.30 * rain_rip) + swell * near_fade;
	vec3 n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world);
	float ndv = clamp(dot(view_dir, n), 0.0, 1.0);
	// Physical Schlick Fresnel (IOR ~1.333) for crisp grazing sky & structure reflections.
	float fresnel = clamp(0.02 + 0.98 * pow(1.0 - ndv, 4.2), 0.0, 1.0);

	// Baked-depth shoal transition + delicate marsh-silt shoreline edge.
	float depth_m = max(v_water_depth, 0.0);
	float shore = smoothstep(0.02, max(shore_fade, 0.08), depth_m);
	float rim_fade = smoothstep(0.02, 0.14, depth_m);
	float shallow_damp = smoothstep(0.05, 0.65, depth_m);
	float silt_noise = (n1.x + n2.y) * 0.5;
	float silt_band = (1.0 - smoothstep(0.06, 0.36 + silt_noise * 0.14, depth_m))
			* smoothstep(0.01, 0.08, depth_m);
	float silt_wave = 0.65 + 0.35 * sin(p.x * 1.3 + TIME * 1.1) * cos(p.y * 1.15 - TIME * 0.9);
	float shore_edge = clamp(silt_band * silt_wave, 0.0, 1.0);

	vec3 shoal_tint = mix(shallow_color, deep_color, clamp(shore * (0.48 + 0.52 * fresnel), 0.0, 1.0));
	ALBEDO = mix(shoal_tint, vec3(0.66, 0.68, 0.60), shore_edge * 0.42);
	ALPHA = clamp((mix(0.16, opacity, shore) + fresnel * 0.14 * shallow_damp + shore_edge * 0.14) * rim_fade, 0.0, 0.97);

	float rain_rough = rain_wetness * 0.09;
	ROUGHNESS = clamp(mix(0.12, 0.025, fresnel * (0.45 + 0.55 * shallow_damp)) + rain_rough, 0.022, 0.28);
	METALLIC = mix(0.10, 0.42, fresnel * shallow_damp);
	SPECULAR = 1.0;

	// Analytical morning sky sheen along reflection vector + warm golden sun path.
	vec3 refl_dir = reflect(-view_dir, n);
	float sky_up = clamp(refl_dir.y, 0.0, 1.0);
	float horizon_warm = pow(1.0 - sky_up, 2.5);
	vec3 refl_sky = mix(sky_reflect_zenith, sky_reflect_horizon, horizon_warm);

	vec3 to_sun = normalize(-sun_direction);
	vec3 half_v = normalize(view_dir + to_sun);
	float ndh = max(dot(n, half_v), 0.0);
	float sun_glint = (pow(ndh, 300.0) * 3.4 + pow(ndh, 44.0) * 0.28) * shallow_damp * (1.0 - rain_wetness * 0.65);

	float refl_mask = shore * (0.35 + 0.65 * shallow_damp);
	EMISSION = mix(deep_color * 0.02, refl_sky, fresnel) * sky_amount * refl_mask
			+ vec3(0.58, 0.61, 0.56) * shore_edge * 0.10
			+ sun_color * sun_glint * shore;
}
