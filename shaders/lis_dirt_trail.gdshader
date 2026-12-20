shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

// Lightweight mobile forest dirt trail shader for lis_forest_freestyle (iOS Metal).
// Renders organic feathered forestry paths with twin worn wheel ruts, mossy center
// median, subtle damp puddle sheen in flat stretches, and clean water/slope fades.

uniform sampler2D tex_dirt_diff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_arm : filter_linear_mipmap, repeat_enable;
uniform vec3 dirt_tint : source_color = vec3(0.60, 0.45, 0.30);
uniform vec3 rut_tint : source_color = vec3(0.32, 0.23, 0.16);
uniform vec3 median_tint : source_color = vec3(0.34, 0.44, 0.22);
uniform float water_level = -12.0;
uniform float rain_wetness = 0.0;

varying vec3 v_world;
varying vec3 v_world_nrm;

void vertex() {
	VERTEX.y += 0.045;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float _hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float _vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = _hash2(i);
	float b = _hash2(i + vec2(1.0, 0.0));
	float c = _hash2(i + vec2(0.0, 1.0));
	float d = _hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec2 wuv = v_world.xz * 0.22;
	vec3 diff_raw = texture(tex_dirt_diff, wuv).rgb;
	vec3 arm_raw = texture(tex_dirt_arm, wuv).rgb;
	vec3 nor_raw = texture(tex_dirt_nor, wuv).rgb;

	// Macro world-space variation to break tiling along the 7 m ribbon
	float macro_a = sin(v_world.x * 0.055 + v_world.z * 0.041) * cos(v_world.z * 0.049 - v_world.x * 0.033);
	float n_edge = _vnoise(v_world.xz * 0.28) * 0.65 + _vnoise(v_world.xz * 0.82 + vec2(7.3, 3.1)) * 0.35;
	float n_detail = _vnoise(v_world.xz * 0.14 + vec2(12.4, 5.7));

	// Organic feathered ribbon edges using UV.y (0..1 across trail width)
	float edge_d = abs(UV.y - 0.5) * 2.0 + (n_edge - 0.5) * 0.30;
	float edge_alpha = 1.0 - smoothstep(0.42, 0.94, edge_d);

	// Twin worn wheel / forestry ruts centered at UV.y = 0.30 and 0.70
	float rut_l = 1.0 - smoothstep(0.04, 0.15, abs(UV.y - 0.30 + (n_edge - 0.5) * 0.04));
	float rut_r = 1.0 - smoothstep(0.04, 0.15, abs(UV.y - 0.70 - (n_edge - 0.5) * 0.04));
	float rut_mask = clamp(max(rut_l, rut_r), 0.0, 1.0);

	// Broken mossy / pine-needle center median around UV.y = 0.50
	float median_band = 1.0 - smoothstep(0.03, 0.16, abs(UV.y - 0.50));
	float median_mask = clamp(median_band * smoothstep(0.32, 0.78, n_detail) * (1.0 - rut_mask), 0.0, 1.0);

	vec3 base_col = diff_raw * dirt_tint * (0.88 + 0.20 * macro_a);
	vec3 col = mix(base_col, diff_raw * rut_tint * 0.90, rut_mask * 0.80);
	col = mix(col, diff_raw * median_tint * 1.10, median_mask * 0.65);

	// Rain-only puddles inside flat rut stretches (zero white specular glare on sunny days)
	float flat_ok = smoothstep(0.955, 0.990, v_world_nrm.y);
	float puddle_n = _vnoise(v_world.xz * 0.19 + vec2(3.4, 9.2));
	float rain_puddle = rain_wetness * smoothstep(0.45, 0.80, puddle_n) * (0.30 + 0.70 * rut_mask) * flat_ok;
	float wet_mask = clamp(rain_puddle, 0.0, 1.0);

	col = mix(col, col * vec3(0.58, 0.56, 0.54), wet_mask * 0.65);

	float rough = clamp(mix(0.86, 0.97, arm_raw.g), 0.80, 0.98);
	rough = mix(rough, 0.78, rut_mask * 0.28);
	rough = mix(rough, 0.14, wet_mask * 0.85);

	// Distance-faded normals
	float dist = distance(CAMERA_POSITION_WORLD, v_world);
	float nrm_fade = 1.0 - smoothstep(45.0, 180.0, dist);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nor_raw, clamp(nrm_fade * (1.0 - wet_mask * 0.70), 0.0, 1.0));
	NORMAL_MAP_DEPTH = 0.88;

	// Cleanly fade out near water, on steep cliffs, and at long distance
	float water_fade = smoothstep(water_level + 1.8, water_level + 4.8, v_world.y);
	float slope_fade = smoothstep(0.72, 0.88, v_world_nrm.y);
	float dist_fade = 1.0 - smoothstep(220.0, 320.0, dist);

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.12, 0.52, wet_mask);
	AO = mix(1.0, arm_raw.r, 0.60);
	ALPHA = clamp(edge_alpha * water_fade * slope_fade * dist_fade * 0.86, 0.0, 0.86);
}
