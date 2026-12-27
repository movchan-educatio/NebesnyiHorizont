shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Seamless multi-scale Ruins ground blending shader (iOS Metal 60 FPS).
// Eliminates checkerboard tiling and the +/-238m seam between FPV_Ruins_Map and OuterRuinsGround
// by blending dirt, gravel, and sparse weathered dry grass in continuous world space.

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_dirt_nor = true;
uniform bool has_gravel_nor = true;
uniform bool has_grass_tex = true;

uniform float grass_bias : hint_range(0.0, 1.0) = 0.08;
uniform vec3 dirt_tint : source_color = vec3(0.68, 0.64, 0.59);
uniform vec3 gravel_tint : source_color = vec3(0.60, 0.59, 0.57);
uniform vec3 grass_tint : source_color = vec3(0.46, 0.48, 0.34);
uniform vec3 horizon_color : source_color = vec3(0.47, 0.45, 0.43);

varying vec3 v_world;
varying vec3 v_world_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = vnoise(p) * 0.56;
	v += vnoise(p * 2.13 + vec2(17.4, -11.8)) * 0.29;
	v += vnoise(p * 4.47 + vec2(-9.2, 23.6)) * 0.15;
	return v;
}

vec2 rot_uv(vec2 p) {
	return vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	vec2 xz = v_world.xz;

	// Dual-scale rotated sampling kills grid/checkerboard repetition from low and high altitude.
	vec2 uv_near = xz * 0.145;
	vec2 uv_far = rot_uv(xz) * 0.043 + vec2(13.7, -7.9);
	float dist_blend = smoothstep(32.0, 185.0, dist);

	vec3 dirt_a = texture(dirt_tex, uv_near).rgb;
	vec3 dirt_b = texture(dirt_tex, uv_far).rgb;
	vec3 col_dirt = mix(dirt_a, dirt_b, 0.35 + 0.40 * dist_blend) * dirt_tint;

	vec3 grav_a = texture(gravel_tex, xz * 0.16 + vec2(4.2, 9.1)).rgb;
	vec3 grav_b = texture(gravel_tex, rot_uv(xz) * 0.051 + vec2(-5.4, 12.3)).rgb;
	vec3 col_gravel = mix(grav_a, grav_b, 0.35 + 0.40 * dist_blend) * gravel_tint;

	// Multi-octave organic biome masks (continuous across +/-238m seam).
	float macro_a = fbm3(xz * 0.011 + vec2(3.1, 7.4));
	float macro_b = fbm3(xz * 0.038 + vec2(-19.2, 11.7));
	float micro_n = vnoise(xz * 0.19 + vec2(8.3, -4.5));

	float gravel_w = smoothstep(0.36, 0.72, macro_a * 0.65 + macro_b * 0.35);
	vec3 col = mix(col_dirt, col_gravel, gravel_w * 0.78);

	// Muted sparse dry steppe grass patches (never neon/polygonal green).
	if (has_grass_tex) {
		float grass_n = fbm3(xz * 0.024 + vec2(41.2, -28.6));
		float grass_lo = mix(0.60, 0.38, grass_bias);
		float grass_w = smoothstep(grass_lo, grass_lo + 0.24, grass_n + (micro_n - 0.5) * 0.14);
		// Keep dry earth dominant near heavy rubble & city core.
		vec3 gr_t = texture(grass_tex, xz * 0.11 + vec2(2.1, -6.4)).rgb;
		float gr_luma = dot(gr_t, vec3(0.2126, 0.7152, 0.0722));
		gr_t = mix(vec3(gr_luma), gr_t, 0.55) * grass_tint;
		col = mix(col, gr_t, clamp(grass_w * mix(0.42, 0.72, grass_bias), 0.0, 0.72));
	}

	// Macro tonal & warm/cool earth breakup across the whole wasteland.
	float tone_var = mix(0.84, 1.14, macro_a * 0.55 + macro_b * 0.30 + micro_n * 0.15);
	vec3 tint_shift = mix(vec3(0.95, 0.96, 1.00), vec3(1.05, 1.01, 0.94), macro_b);
	col *= tone_var * tint_shift;

	// Subtle far aerial blend toward warm dusty industrial twilight horizon.
	float haze = smoothstep(340.0, 1280.0, dist);
	col = mix(col, horizon_color, haze * 0.62);

	// Distance-faded surface normals.
	float nrm_fade = 1.0 - smoothstep(42.0, 170.0, dist);
	vec3 wn = normalize(FRONT_FACING ? v_world_nrm : -v_world_nrm);
	if (nrm_fade > 0.01 && (has_dirt_nor || has_gravel_nor)) {
		vec3 n_d = has_dirt_nor ? (texture(dirt_nor, uv_near).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0);
		vec3 n_g = has_gravel_nor ? (texture(gravel_nor, xz * 0.16 + vec2(4.2, 9.1)).rgb * 2.0 - 1.0) : n_d;
		vec3 n_ts = mix(n_d, n_g, gravel_w * 0.78);
		vec3 world_n = normalize(wn + vec3(n_ts.x, 0.0, n_ts.y) * (0.58 * nrm_fade));
		NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.90, 0.96, gravel_w * 0.5 + haze * 0.5), 0.84, 0.98);
	METALLIC = 0.0;
	SPECULAR = 0.11;
}
