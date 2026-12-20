shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Photoreal ground shader for the procedural frontline maps (MEDIUM / HIGH).
//
// Four PBR layers are blended per pixel:
//   * grass       - vertex COLOR.r broad patches + fBm,
//   * dry soil    - dirt / road between grass patches,
//   * rock        - exposed by slope blending,
//   * wet shore   - mud band hugging the local water line.
//
// Anti-tiling from 30-200 m altitude: a second rotated UV set with a ~22 m
// repeat is blended in with distance, and two world-space macro variation
// scales (~48 m and ~210 m) modulate luminance and hue.  No extra textures.
//
// Procedural puddles collect on flat dry soil / road: roughness 0.04, darker
// albedo, flat normals that mirror sky / reflection-probe radiance, and cheap
// animated rain ripples.  Everything is ALU on top of the existing fetches.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 grass_tint : source_color = vec4(1.0);
uniform vec4 dirt_tint : source_color = vec4(1.0);
uniform vec4 rock_tint : source_color = vec4(1.0);
uniform vec4 mud_tint : source_color = vec4(1.0);
uniform vec4 map_edge_tint : source_color = vec4(0.66, 0.67, 0.62, 1.0);
uniform float map_edge_start = 162.0;
uniform float map_edge_end = 192.0;

uniform float detail_scale : hint_range(0.01, 1.0) = 0.16;
uniform float macro_scale : hint_range(0.001, 0.2) = 0.02;
uniform float grass_bias : hint_range(-1.0, 1.0) = 0.0;
uniform float mud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float wet_height = -999.0;
uniform float wet_falloff : hint_range(0.5, 30.0) = 4.0;
uniform float shore_width : hint_range(0.2, 6.0) = 0.65;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.85;
uniform float grass_roughness : hint_range(0.0, 1.0) = 0.94;
uniform float dirt_roughness : hint_range(0.0, 1.0) = 0.93;
uniform float rock_roughness : hint_range(0.0, 1.0) = 0.86;
uniform float mud_roughness : hint_range(0.0, 1.0) = 0.78;
uniform float macro_contrast : hint_range(0.0, 1.0) = 0.28;
uniform float far_macro_strength : hint_range(0.0, 1.0) = 0.55;
uniform float micro_strength : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_shadow_strength : hint_range(0.0, 0.5) = 0.16;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.2;
uniform float shore_wetness_boost : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	return value_noise(p) * 0.62 + value_noise(p * 2.03 + 7.31) * 0.38;
}

// Two staggered raindrop ring layers break up the regular cell grid; returns an xy normal offset.
vec2 rain_ripple_layer(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash12(cell);
	vec2 c = (vec2(hash12(cell + 3.1), hash12(cell + 7.7)) - 0.5) * 0.62;
	vec2 d = f - c;
	float r = length(d);
	float ph = fract(t * 0.80 + h);
	float env = sin(ph * 3.14159) * (1.0 - ph) * (1.0 - smoothstep(0.0, 0.40, r));
	float wave = sin((r - ph * 0.38) * 30.0) * env;
	return (d / max(r, 0.004)) * wave;
}

vec2 rain_ripple(vec2 p, float t) {
	vec2 p2 = vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80) * 1.43 + vec2(17.3, 9.1);
	return (rain_ripple_layer(p, t) + rain_ripple_layer(p2, t * 1.13) * 0.72) * 0.5;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = v_world.xz * detail_scale;
	// Second, rotated ~22 m UV set.  Blended in with distance it dissolves the
	// short repeat so no tile grid is visible from 30-200 m altitude.
	vec2 uv_b = vec2(v_world.x * 0.042 + v_world.z * 0.019,
			v_world.z * 0.042 - v_world.x * 0.019);
	// Close-range grain: 0.6 m tiles.
	vec2 uv_c = vec2(v_world.x * 1.15 + v_world.z * 0.35,
			v_world.z * 1.15 - v_world.x * 0.35);
	vec2 macro_uv = v_world.xz * macro_scale;

	float macro = COLOR.r;
	float grain = COLOR.g;
	float slope = clamp(max(1.0 - v_world_normal.y, COLOR.b), 0.0, 1.0);
	float ao_baked = clamp(COLOR.a, 0.85, 1.0);
	float cavity = smoothstep(0.0, 1.0, clamp((0.96 - ao_baked) / 0.11, 0.0, 1.0));
	float ridge = clamp((ao_baked - 0.96) / 0.04, 0.0, 1.0);
	float broad = fbm2(macro_uv * 3.0);
	float fine = fbm2(vec2(v_world.x + v_world.z * 0.7, v_world.z - v_world.x * 0.35) * 0.55);
	float view_dist = length(v_world - CAMERA_POSITION_WORLD);
	float micro_fade = 1.0 - smoothstep(25.0, 140.0, view_dist);
	float far_t = smoothstep(30.0, 200.0, view_dist);

	// ---- 4-layer weights: grass / dry soil / rock (slope) / wet shore -----
	float grass_w = smoothstep(0.30, 0.74, macro * 0.72 + broad * 0.28 + grass_bias);
	float dirt_w = (1.0 - grass_w) * (0.35 + grain * 0.65);
	float rock_w = smoothstep(0.18, 0.52, slope + (grain - 0.5) * 0.12);
	float has_water = step(-900.0, wet_height);
	float shore_band = (1.0 - smoothstep(wet_height + 0.02, wet_height + shore_width + (grain - 0.5) * 0.28, v_world.y)) * has_water;
	float mud_w = max((1.0 - smoothstep(wet_height, wet_height + wet_falloff, v_world.y)) * mud_amount, shore_band * 0.82);

	grass_w *= 1.0 - rock_w;
	dirt_w *= 1.0 - rock_w;

	float sum_w = grass_w + dirt_w + rock_w + mud_w + 0.0001;
	grass_w /= sum_w;
	dirt_w /= sum_w;
	rock_w /= sum_w;
	mud_w /= sum_w;

	// ---- albedo: near detail + far anti-tile set ---------------------------
	float far_mix = mix(0.24, 0.68, far_t);
	vec3 c_grass = mix(texture(grass_albedo, uv).rgb, texture(grass_albedo, uv_b).rgb, far_mix) * grass_tint.rgb;
	vec3 c_dirt = mix(texture(dirt_albedo, uv).rgb, texture(dirt_albedo, uv_b).rgb, far_mix) * dirt_tint.rgb;
	vec3 c_rock = mix(texture(rock_albedo, uv).rgb, texture(rock_albedo, uv_b).rgb, far_mix) * rock_tint.rgb;
	vec3 c_mud = mix(texture(mud_albedo, uv).rgb, texture(mud_albedo, uv_b).rgb, far_mix) * mud_tint.rgb;

	vec3 albedo = c_grass * grass_w + c_dirt * dirt_w + c_rock * rock_w + c_mud * mud_w;
	vec3 micro = texture(dirt_albedo, uv_c).rgb;
	float micro_l = dot(micro, vec3(0.299, 0.587, 0.114));
	albedo *= mix(1.0, mix(0.90, 1.10, micro_l), micro_strength * micro_fade);

	// Two world-space macro variation scales (~48 m and ~210 m).
	float macro_a = value_noise(v_world.xz * 0.021);
	float macro_b = value_noise(v_world.xz * 0.067 + vec2(13.7, 29.3));
	float macro_far = value_noise(v_world.xz * 0.0048 + vec2(41.3, 7.9));
	float proc_macro = clamp(macro_a * 0.60 + macro_b * 0.40, 0.0, 1.0);
	float macro_lum = mix(1.0 - macro_contrast, 1.0 + macro_contrast,
			clamp(macro * 0.35 + broad * 0.25 + proc_macro * 0.40, 0.0, 1.0));
	float micro_lum = mix(0.93, 1.07, clamp(proc_macro * 0.55 + fine * 0.45, 0.0, 1.0));
	vec3 hue_mod = mix(vec3(0.96, 1.02, 0.96), vec3(1.04, 0.99, 0.95), macro_b);
	float far_strength = far_macro_strength * (0.35 + 0.65 * far_t);
	float far_lum = mix(1.0, mix(0.84, 1.13, macro_far), far_strength);
	vec3 far_hue = mix(vec3(1.0), mix(vec3(0.95, 1.03, 0.94), vec3(1.05, 0.98, 0.92), macro_far), far_strength);
	albedo *= macro_lum * micro_lum * hue_mod * far_lum * far_hue;

	// Wet ground / shoreline is darker and slightly more saturated.
	float lowland = 1.0 - smoothstep(wet_height - 0.15, wet_height + 0.85, v_world.y);
	float wet = clamp((mud_w * 0.35 + lowland * (0.45 + cavity * 0.35)) * mud_amount, 0.0, 0.55);
	wet = max(wet, shore_band * 0.72);
	float capillary_shore = (1.0 - smoothstep(wet_height - 0.06, wet_height + 0.36 + (grain - 0.5) * 0.16, v_world.y)) * has_water * shore_wetness_boost;
	albedo *= mix(1.0, 0.68, wet);
	albedo *= mix(1.0, 0.56, capillary_shore * 0.85);
	albedo = mix(albedo, albedo * vec3(0.95, 0.94, 0.93), cavity * 0.30);
	albedo *= mix(1.0, 0.86, cavity) * (1.0 + ridge * 0.03);

	float edge_metric = max(abs(v_world.x), abs(v_world.z));
	float edge_warp = (macro_a - 0.5) * 14.0 + (macro_b - 0.5) * 6.0;
	float edge_org = smoothstep(map_edge_start - 10.0, map_edge_end - 4.0, edge_metric + edge_warp);
	float edge_pin = smoothstep(map_edge_end - 8.0, map_edge_end, edge_metric);
	float edge_blend = max(edge_org, edge_pin);

	float edge_grass_w = smoothstep(0.30, 0.74, macro_a * 0.72 + macro_b * 0.28 + grass_bias);
	float edge_lum = mix(1.0 - macro_contrast * 0.65, 1.0 + macro_contrast * 0.65,
			clamp(macro_a * 0.65 + macro_b * 0.35, 0.0, 1.0));
	vec3 edge_hue = mix(vec3(0.96, 1.02, 0.96), vec3(1.04, 0.99, 0.95), macro_b);
	vec3 seam_albedo = mix((c_grass * edge_grass_w + c_dirt * (1.0 - edge_grass_w))
			* edge_lum * edge_hue, map_edge_tint.rgb * edge_lum, 0.14);
	albedo = mix(albedo, seam_albedo, edge_blend);

	vec2 cloud_uv = v_world.xz * 0.0042 + vec2(TIME * 0.006, TIME * 0.0035);
	float cloud_w = fbm2(cloud_uv + vec2(fbm2(cloud_uv * 0.55 + vec2(4.2, -3.1)) * 0.45));
	float cloud_mul = mix(1.0 - cloud_shadow_strength * 0.72, 1.0 + cloud_shadow_strength * 0.16,
			smoothstep(0.28, 0.78, cloud_w));
	albedo *= cloud_mul;

	// ---- procedural puddles on flat dry soil / road ------------------------
	float puddle_noise = value_noise(v_world.xz * 0.10 + vec2(3.1, 7.7)) * 0.42
			+ value_noise(v_world.xz * 0.29 + vec2(11.4, -5.2)) * 0.38
			+ value_noise(v_world.xz * 0.73 + vec2(-6.8, 14.2)) * 0.20;
	float flat_mask = smoothstep(0.14, 0.03, slope);
	float bare_ground = smoothstep(0.22, 0.58, dirt_w + mud_w * 0.85 + cavity * 0.55 + rain_wetness * 0.25);
	float puddle_field = puddle_noise * 0.82 + cavity * 0.18;
	float puddle_amt = clamp(puddle_amount + rain_wetness * 0.42 + wet * 0.25, 0.0, 0.90);
	float p_lo = mix(0.70, 0.50, puddle_amt);
	float puddle_raw = smoothstep(p_lo, p_lo + 0.12, puddle_field)
			* flat_mask * bare_ground * (1.0 - shore_band) * (1.0 - edge_blend * 0.9);
	float puddle = smoothstep(0.30, 0.72, puddle_raw);
	float puddle_rim = smoothstep(0.05, 0.50, puddle_raw);
	albedo *= mix(1.0, 0.78, clamp(rain_wetness * 0.30, 0.0, 0.32));
	albedo *= mix(1.0, 0.72, puddle_rim);
	albedo = mix(albedo, albedo * vec3(0.42, 0.45, 0.48), puddle);

	ALBEDO = albedo;
	AO = mix(mix(1.0, 0.85, cavity), 1.0, edge_blend);
	AO_LIGHT_AFFECT = 0.35;

	// ---- normals -----------------------------------------------------------
	float detail_fade = 1.0 - smoothstep(120.0, 700.0, view_dist);
	vec3 n_grass = texture(grass_normal, uv).rgb * 2.0 - 1.0;
	vec3 n_dirt = texture(dirt_normal, uv).rgb * 2.0 - 1.0;
	vec3 n_rock = texture(rock_normal, uv).rgb * 2.0 - 1.0;
	vec3 n_mud = texture(mud_normal, uv).rgb * 2.0 - 1.0;
	vec3 n = n_grass * grass_w + n_dirt * dirt_w + n_rock * rock_w + n_mud * mud_w;
	vec3 n_micro = texture(dirt_normal, uv_c).rgb * 2.0 - 1.0;
	n += n_micro * micro_strength * micro_fade * 0.85;
	n.xy *= normal_strength * detail_fade * (1.0 - edge_blend * 0.85) * (1.0 - puddle * 0.97) * (1.0 - capillary_shore * 0.62);
	// Subtle surface ripples: soft staggered rain rings while it rains, faint wind shiver otherwise.
	if (puddle > 0.01) {
		vec2 ripple = rain_ripple(v_world.xz * 1.45, TIME) * rain_wetness * 0.18;
		ripple += vec2(sin(v_world.x * 3.1 + TIME * 1.7), cos(v_world.z * 2.7 + TIME * 1.3)) * 0.018;
		n.xy += ripple * puddle * micro_fade;
	}
	n.z = max(n.z, 0.25);
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(1.35, 0.22, edge_blend);

	// ---- roughness / specular ---------------------------------------------
	float rough = grass_roughness * grass_w + dirt_roughness * dirt_w
			+ rock_roughness * rock_w + mud_roughness * mud_w;
	rough += (fine - 0.5) * 0.08;
	float tex_luma = dot(albedo, vec3(0.299, 0.587, 0.114));
	rough = clamp(rough + (tex_luma - 0.48) * 0.28 - cavity * 0.08, 0.18, 0.98);
	float seam_rough = grass_roughness * edge_grass_w + dirt_roughness * (1.0 - edge_grass_w);
	float surface_rough = clamp(mix(mix(rough, 0.54, wet * 0.65 + rain_wetness * 0.25), seam_rough, edge_blend), 0.34, 1.0);
	surface_rough = mix(surface_rough, mix(0.36, 0.26, shore_wetness_boost), shore_band * 0.72);
	surface_rough = mix(surface_rough, 0.46, puddle_rim * 0.65);
	ROUGHNESS = mix(mix(surface_rough, 0.09, capillary_shore * 0.88), 0.04, puddle);
	float spec_base = mix(mix(0.28, 0.42, wet), 0.92, max(puddle, rain_wetness * 0.20));
	SPECULAR = mix(spec_base, 0.88, capillary_shore * 0.85);
	METALLIC = 0.0;
}
