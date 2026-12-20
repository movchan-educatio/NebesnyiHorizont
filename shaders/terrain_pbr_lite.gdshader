shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Cheap terrain variant for the low-end presets (LOW / 120 FPS / SMOOTH).
//
// The full terrain_pbr.gdshader samples 14 textures per pixel (two UV sets for
// four layers, plus two detail maps) and evaluates two fBm noise fields.
// Fragment cost dominated the frame time on Intel UHD.  This variant keeps the
// four-layer blend that gives each map its colour identity but:
//   * samples every albedo and normal map once (8 textures instead of 14),
//   * replaces the two fBm fields with two cheap value-noise taps,
//   * derives the micro grain from the existing macro noise and vertex colour,
//   * uses a constant per-layer roughness.
//
// On the ground it reads as the same battlefield from FPV altitude; the loss is
// only visible when hovering a metre above the dirt.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap, repeat_enable;

uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap, repeat_enable;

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
uniform float normal_strength : hint_range(0.0, 2.0) = 0.95;
uniform float grass_roughness : hint_range(0.0, 1.0) = 0.94;
uniform float dirt_roughness : hint_range(0.0, 1.0) = 0.93;
uniform float rock_roughness : hint_range(0.0, 1.0) = 0.86;
uniform float mud_roughness : hint_range(0.0, 1.0) = 0.78;
uniform float macro_contrast : hint_range(0.0, 1.0) = 0.28;
uniform float cloud_shadow_strength : hint_range(0.0, 0.5) = 0.16;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float far_macro_strength : hint_range(0.0, 1.0) = 0.55;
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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float macro = COLOR.r;
	float grain = COLOR.g;
	float slope = clamp(max(1.0 - v_world_normal.y, COLOR.b), 0.0, 1.0);
	float ao_baked = clamp(COLOR.a, 0.85, 1.0);
	float cavity = smoothstep(0.0, 1.0, clamp((0.96 - ao_baked) / 0.11, 0.0, 1.0));
	float ridge = clamp((ao_baked - 0.96) / 0.04, 0.0, 1.0);

	// Dual-scale world-space procedural macro noise (0.021 & 0.067) using stable
	// hash12 value noise (avoids mobile float16 sin() quantization artifacts).
	float macro_a = value_noise(v_world.xz * 0.021);
	float macro_b = value_noise(v_world.xz * 0.067 + vec2(13.7, 29.3));

	// Low-frequency C^1 domain warp + per-layer rotated/scaled UVs eliminate
	// visible field grids from altitude while keeping mip derivatives smooth.
	vec2 uv = v_world.xz * detail_scale;
	vec2 uv_warp = vec2(macro_a - 0.5, macro_b - 0.5) * 0.18;
	vec2 uv_grass = vec2(uv.x * 0.927 + uv.y * 0.375, -uv.x * 0.375 + uv.y * 0.927) + uv_warp;
	vec2 uv_dirt = (vec2(uv.x * 0.799 - uv.y * 0.602, uv.x * 0.602 + uv.y * 0.799) + uv_warp * 0.8) * 1.07;
	vec2 uv_rock = (vec2(uv.x * 0.602 + uv.y * 0.799, -uv.x * 0.799 + uv.y * 0.602) - uv_warp * 0.6) * 0.93;
	vec2 uv_mud = (vec2(uv.x * 0.966 - uv.y * 0.259, uv.x * 0.259 + uv.y * 0.966) + uv_warp * 0.9) * 1.13;

	// ---- layer weights (same thresholds as the full shader) ----------------
	float grass_w = smoothstep(0.30, 0.74, macro * 0.72 + grain * 0.28 + grass_bias);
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

	// ---- albedo: one anti-tiled sample per layer --------------------------
	vec3 tex_grass = texture(grass_albedo, uv_grass).rgb * grass_tint.rgb;
	vec3 tex_dirt = texture(dirt_albedo, uv_dirt).rgb * dirt_tint.rgb;
	vec3 albedo = tex_grass * grass_w
			+ tex_dirt * dirt_w
			+ texture(rock_albedo, uv_rock).rgb * rock_tint.rgb * rock_w
			+ texture(mud_albedo, uv_mud).rgb * mud_tint.rgb * mud_w;

	float proc_macro = clamp(macro_a * 0.60 + macro_b * 0.40, 0.0, 1.0);
	float view_dist = length(v_world - CAMERA_POSITION_WORLD);
	float micro_fade = 1.0 - smoothstep(10.0, 46.0, view_dist);
	// Derive the micro grain from the two macro taps and the vertex colour: the
	// old third value_noise() cost four extra hashes for detail that is only
	// visible within 46 m and is already dominated by the normal map.
	float micro_c = clamp(proc_macro * 0.55 + grain * 0.45, 0.0, 1.0);
	float micro_var = clamp(grain * 0.55 + micro_c * 0.45, 0.0, 1.0);
	float macro_lum = mix(1.0 - macro_contrast, 1.0 + macro_contrast,
			clamp(macro * 0.45 + proc_macro * 0.45 + grain * 0.10, 0.0, 1.0));
	float micro_lum = mix(0.93, 1.07, clamp(proc_macro * 0.60 + micro_var * 0.40, 0.0, 1.0))
			* (1.0 + (micro_c - 0.5) * 0.10 * micro_fade);
	vec3 hue_mod = mix(vec3(0.96, 1.02, 0.96), vec3(1.04, 0.99, 0.95), macro_b);
	// Second, ~210 m world-space macro scale kills repeat from 30-200 m altitude.
	float view_far_t = smoothstep(30.0, 200.0, view_dist);
	float macro_far = value_noise(v_world.xz * 0.0048 + vec2(41.3, 7.9));
	float far_strength = far_macro_strength * (0.35 + 0.65 * view_far_t);
	float far_lum = mix(1.0, mix(0.84, 1.13, macro_far), far_strength);
	vec3 far_hue = mix(vec3(1.0), mix(vec3(0.95, 1.03, 0.94), vec3(1.05, 0.98, 0.92), macro_far), far_strength);
	albedo *= macro_lum * micro_lum * hue_mod * far_lum * far_hue;

	// Baked cavity/trench/crater/roadside-verge AO + damp lowland wetness
	float lowland = 1.0 - smoothstep(wet_height - 0.15, wet_height + 0.85, v_world.y);
	float wet = clamp((mud_w * 0.35 + lowland * (0.45 + cavity * 0.35)) * mud_amount, 0.0, 0.55);
	// Rain wetness is driven from BigLevel._sync_terrain_and_water_shaders();
	// the shader used to ignore it, so storms left the terrain bone dry.
	wet = clamp(max(wet, rain_wetness * 0.62), 0.0, 0.75);
	wet = max(wet, shore_band * 0.72);
	float capillary_shore = (1.0 - smoothstep(wet_height - 0.06, wet_height + 0.36 + (grain - 0.5) * 0.16, v_world.y)) * has_water * shore_wetness_boost;
	albedo *= mix(1.0, 0.70, wet);
	albedo *= mix(1.0, 0.56, capillary_shore * 0.85);
	albedo = mix(albedo, albedo * vec3(0.95, 0.94, 0.93), cavity * 0.30);
	albedo *= mix(1.0, 0.86, cavity) * (1.0 + ridge * 0.03);
	// Carry textured grass & dirt across the 192 m border into HorizonRing so
	// playable margins never turn into bald clay and leave zero square cut.
	float edge_metric = max(abs(v_world.x), abs(v_world.z));
	float edge_warp = (macro_a - 0.5) * 14.0 + (macro_b - 0.5) * 6.0;
	float edge_org = smoothstep(map_edge_start - 10.0, map_edge_end - 4.0, edge_metric + edge_warp);
	float edge_pin = smoothstep(map_edge_end - 8.0, map_edge_end, edge_metric);
	float edge_blend = max(edge_org, edge_pin);

	float edge_grass_w = smoothstep(0.30, 0.74, macro_a * 0.72 + macro_b * 0.28 + grass_bias);
	float edge_lum = mix(1.0 - macro_contrast * 0.65, 1.0 + macro_contrast * 0.65,
			clamp(macro_a * 0.65 + macro_b * 0.35, 0.0, 1.0));
	vec3 edge_hue = mix(vec3(0.96, 1.02, 0.96), vec3(1.04, 0.99, 0.95), macro_b);
	vec3 seam_albedo = mix((tex_grass * edge_grass_w + tex_dirt * (1.0 - edge_grass_w))
			* edge_lum * edge_hue, map_edge_tint.rgb * edge_lum, 0.14);
	albedo = mix(albedo, seam_albedo, edge_blend);

	// Soft drifting cloud-shadow patches using non-periodic value noise.  The
	// domain warp reuses the macro taps instead of paying for a third noise.
	vec2 cloud_uv = v_world.xz * 0.0042 + vec2(TIME * 0.006, TIME * 0.0035);
	float cloud_w = value_noise(cloud_uv + vec2(macro_a - 0.5, macro_b - 0.5) * 0.45);
	float cloud_mul = mix(1.0 - cloud_shadow_strength * 0.72, 1.0 + cloud_shadow_strength * 0.16,
			smoothstep(0.28, 0.78, cloud_w));
	albedo *= cloud_mul;

	// Cheap procedural puddles on flat dry soil / road (two value-noise taps + vertex grain).
	float puddle_noise = value_noise(v_world.xz * 0.10 + vec2(3.1, 7.7)) * 0.48
			+ value_noise(v_world.xz * 0.33 + vec2(11.4, -5.2)) * 0.32
			+ grain * 0.20;
	float flat_mask = smoothstep(0.14, 0.03, slope);
	float bare_ground = smoothstep(0.22, 0.58, dirt_w + mud_w * 0.85 + cavity * 0.55 + rain_wetness * 0.25);
	float puddle_field = puddle_noise * 0.82 + cavity * 0.18;
	float puddle_amt = clamp(puddle_amount + rain_wetness * 0.42 + wet * 0.25, 0.0, 0.90);
	float p_lo = mix(0.70, 0.50, puddle_amt);
	float puddle_raw = smoothstep(p_lo, p_lo + 0.12, puddle_field)
			* flat_mask * bare_ground * (1.0 - shore_band) * (1.0 - edge_blend * 0.9);
	float puddle = smoothstep(0.30, 0.72, puddle_raw);
	float puddle_rim = smoothstep(0.05, 0.50, puddle_raw);
	albedo *= mix(1.0, 0.72, puddle_rim);
	albedo = mix(albedo, albedo * vec3(0.42, 0.45, 0.48), puddle);

	ALBEDO = albedo;
	AO = mix(mix(1.0, 0.85, cavity), 1.0, edge_blend);
	AO_LIGHT_AFFECT = 0.35;

	// Normal mapping: blend normal maps per layer, rotated back to world tangent frame
	vec3 n_grass = texture(grass_normal, uv_grass).rgb * 2.0 - 1.0;
	vec3 n_dirt = texture(dirt_normal, uv_dirt).rgb * 2.0 - 1.0;
	vec3 n_rock = texture(rock_normal, uv_rock).rgb * 2.0 - 1.0;
	vec3 n_mud = texture(mud_normal, uv_mud).rgb * 2.0 - 1.0;
	n_grass.xy = vec2(n_grass.x * 0.927 - n_grass.y * 0.375, n_grass.x * 0.375 + n_grass.y * 0.927);
	n_dirt.xy = vec2(n_dirt.x * 0.799 + n_dirt.y * 0.602, -n_dirt.x * 0.602 + n_dirt.y * 0.799);
	n_rock.xy = vec2(n_rock.x * 0.602 - n_rock.y * 0.799, n_rock.x * 0.799 + n_rock.y * 0.602);
	n_mud.xy = vec2(n_mud.x * 0.966 + n_mud.y * 0.259, -n_mud.x * 0.259 + n_mud.y * 0.966);
	vec3 n = n_grass * grass_w + n_dirt * dirt_w + n_rock * rock_w + n_mud * mud_w;
	n.xy += vec2(micro_c - 0.5, grain - 0.5) * (0.055 * micro_fade);
	n.xy *= normal_strength * (1.0 - edge_blend * 0.85) * (1.0 - puddle * 0.97) * (1.0 - capillary_shore * 0.62);
	if (puddle > 0.01) {
		vec2 ripple = vec2(sin(v_world.x * 3.1 + TIME * 1.7), cos(v_world.z * 2.7 + TIME * 1.3)) * 0.025;
		n.xy += ripple * puddle * micro_fade;
	}
	n.z = max(n.z, 0.25);
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(1.18, 0.22, edge_blend);

	float base_rough = grass_roughness * grass_w + dirt_roughness * dirt_w
			+ rock_roughness * rock_w + mud_roughness * mud_w;
	float tex_luma = dot(albedo, vec3(0.299, 0.587, 0.114));
	base_rough = clamp(base_rough + (tex_luma - 0.48) * 0.24
			+ (micro_c - 0.5) * 0.09 * micro_fade - cavity * 0.08, 0.18, 0.98);
	float seam_rough = grass_roughness * edge_grass_w + dirt_roughness * (1.0 - edge_grass_w);
	float surface_rough = clamp(mix(mix(base_rough, 0.54, wet * 0.65), seam_rough, edge_blend), 0.34, 1.0);
	surface_rough = mix(surface_rough, mix(0.36, 0.26, shore_wetness_boost), shore_band * 0.72);
	surface_rough = mix(surface_rough, 0.46, puddle_rim * 0.65);
	ROUGHNESS = mix(mix(surface_rough, 0.09, capillary_shore * 0.88), 0.04, puddle);
	float spec_base = mix(mix(mix(0.28, 0.42, wet), 0.24, edge_blend), 0.92, puddle);
	SPECULAR = mix(spec_base, 0.88, capillary_shore * 0.85);
	METALLIC = 0.0;
}

