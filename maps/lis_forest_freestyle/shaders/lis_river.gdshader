shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Lightweight mobile mountain-river water shader for lis_forest_freestyle (2 texture fetches).
// Deep emerald-teal alpine river with crisp Fresnel sky reflections and bank-edge foam.
uniform sampler2D wave_norm : filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.020, 0.068, 0.082);
uniform vec3 shallow_color : source_color = vec3(0.065, 0.175, 0.175);
uniform vec3 sky_refl_color : source_color = vec3(0.42, 0.64, 0.86);
uniform vec3 foam_color : source_color = vec3(0.68, 0.78, 0.84);
uniform vec3 sun_dir = vec3(0.80, 0.40, -0.44);
uniform float rain_wetness = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = distance(CAMERA_POSITION_WORLD, v_world);
	vec2 uv1 = v_world.xz * 0.045 + vec2(0.0, TIME * 0.14);
	vec2 uv2 = v_world.xz * 0.075 + vec2(TIME * 0.04, TIME * 0.21);
	vec3 n1 = texture(wave_norm, uv1).rgb * 2.0 - 1.0;
	vec3 n2 = texture(wave_norm, uv2).rgb * 2.0 - 1.0;
	float ripple_att = 1.0 - smoothstep(120.0, 480.0, dist);
	float rain_boost = 1.0 + rain_wetness * 0.45;
	vec3 wn = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(vec3((n1.x + n2.x) * rain_boost, 3.0, (n1.y + n2.y) * rain_boost)), ripple_att));

	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world);
	float facing = clamp(dot(vec3(0.0, 1.0, 0.0), V), 0.0, 1.0);
	float fres = pow(1.0 - facing, 3.2);

	float edge = clamp(min(UV.x, 1.0 - UV.x), 0.0, 0.5);
	float bank_t = 1.0 - smoothstep(0.02, 0.16, edge);
	vec3 water_col = mix(deep_color, shallow_color, bank_t * 0.65 + fres * 0.25);
	water_col = mix(water_col, sky_refl_color, fres * 0.62);

	vec3 L = normalize(sun_dir);
	vec3 H = normalize(L + V);
	float spec = pow(max(dot(wn, H), 0.0), 108.0) * (0.2 + 0.8 * ripple_att) * (1.0 - rain_wetness * 0.55);
	water_col += vec3(1.0, 0.94, 0.82) * spec * 0.72;

	float ripple_foam = smoothstep(0.42, 0.82, n1.x * 0.5 + n2.y * 0.5 + 0.48);
	float foam = bank_t * ripple_foam * (0.55 + 0.45 * sin(v_world.z * 0.15 + TIME * 1.1));
	water_col = mix(water_col, foam_color, clamp(foam, 0.0, 1.0) * 0.48 * ripple_att);

	ALBEDO = water_col;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = mix(0.11, 0.18, rain_wetness);
	METALLIC = 0.06;
	SPECULAR = 0.92;
}
