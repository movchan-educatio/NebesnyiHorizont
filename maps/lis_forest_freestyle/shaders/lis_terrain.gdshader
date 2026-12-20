shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Lightweight mobile forest floor shader for lis_forest_freestyle (iOS Metal).
// Features 2-scale world-space macro variation, subtle pine-needle earth patches,
// slope/riverbank cliff blending, damp puddle pockets, cool valley shadow lift,
// and altitude-aware blue alpine aerial perspective for distant ridges.
uniform sampler2D tex_floor : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_dirt_tex = false;
uniform sampler2D tex_floor_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 floor_tint : source_color = vec3(0.56, 0.64, 0.38);
uniform vec3 moss_tint : source_color = vec3(0.40, 0.58, 0.31);
uniform vec3 cliff_tint : source_color = vec3(0.58, 0.59, 0.58);
uniform vec3 dirt_tint : source_color = vec3(0.68, 0.56, 0.42);
uniform float water_level = -12.0;
uniform float rain_wetness = 0.0;
uniform vec3 sun_dir = vec3(0.80, 0.40, -0.44);
uniform vec3 ridge_haze_color : source_color = vec3(0.48, 0.68, 0.90);
uniform float ridge_haze_strength = 0.34;

varying vec3 v_world;
varying vec3 v_world_nrm;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wuv = v_world.xz * 0.09;
	vec3 col_floor = texture(tex_floor, wuv).rgb * floor_tint;
	vec3 col_moss = texture(tex_moss, wuv * 0.72).rgb * moss_tint;
	vec3 col_cliff = texture(tex_cliff, v_world.xz * 0.07 + vec2(v_world.y * 0.06, 0.0)).rgb * cliff_tint;

	// 2-scale World-Space Macro Variation (22 m clearing patches + 95 m hillside biome variation)
	float macro_fine = sin(v_world.x * 0.068 + v_world.z * 0.052) * cos(v_world.z * 0.061 - v_world.x * 0.044);
	float macro_broad = sin(v_world.x * 0.015 - v_world.z * 0.018) * cos(v_world.z * 0.011 + v_world.x * 0.013);
	float moss_w = clamp(0.46 + macro_fine * 0.28 + macro_broad * 0.22 + smoothstep(2.0, 28.0, v_world.y) * 0.16, 0.08, 0.94);
	vec3 ground = mix(col_floor, col_moss, moss_w);

	// Subtle warm pine-needle earth patches on gentle clearings and saddles
	float slope = clamp(v_world_nrm.y, 0.0, 1.0);
	float dirt_mask = smoothstep(0.32, 0.72, macro_fine * 0.65 - macro_broad * 0.45) * smoothstep(0.84, 0.95, slope);
	if (has_dirt_tex) {
		vec3 col_dirt = texture(tex_dirt, v_world.xz * 0.14).rgb * dirt_tint;
		ground = mix(ground, col_dirt, dirt_mask * 0.48);
	} else {
		ground = mix(ground, ground * vec3(1.12, 0.96, 0.78), dirt_mask * 0.32);
	}

	// Cool alpine valley tint inside lower shaded basins (subtle lift)
	float valley_t = 1.0 - smoothstep(-6.0, 12.0, v_world.y);
	ground = mix(ground, ground * vec3(0.86, 0.97, 1.12), valley_t * 0.30);

	// Steep slope & rocky riverbank blend
	float rock_w = smoothstep(0.84, 0.54, slope);
	float shore_rock = 1.0 - smoothstep(water_level - 1.0, water_level + 4.5, v_world.y);
	rock_w = clamp(max(rock_w, shore_rock * 0.65), 0.0, 1.0);
	vec3 col = mix(ground, col_cliff, rock_w);

	// Wet shoreline darkening + rain-only damp flat hollows (no dry-day hilltop glare!)
	float wet_shore = 1.0 - smoothstep(water_level - 0.5, water_level + 2.4, v_world.y);
	float flat_mask = smoothstep(0.960, 0.992, slope);
	float puddle_wave = sin(v_world.x * 0.11 + v_world.z * 0.09) * cos(v_world.x * 0.07 - v_world.z * 0.13);
	float puddle_w = clamp(rain_wetness * smoothstep(0.32, 0.78, puddle_wave) * flat_mask * (1.0 - rock_w), 0.0, 1.0);
	col = mix(col, col * vec3(0.50, 0.52, 0.48), max(wet_shore * 0.72, puddle_w * 0.45));

	// Distance alpine pine/granite transition (replaces dark muddy olive far fade)
	float dist = distance(CAMERA_POSITION_WORLD, v_world);
	float far_fade = smoothstep(140.0, 440.0, dist);
	vec3 alpine_far = mix(vec3(0.14, 0.21, 0.14), vec3(0.20, 0.27, 0.20), moss_w) * (0.90 + 0.14 * macro_broad);
	alpine_far = mix(alpine_far, vec3(0.28, 0.30, 0.31), rock_w * 0.70);
	col = mix(col, alpine_far, far_fade * 0.48);

	// Altitude-aware blue alpine ridge aerial perspective
	float ridge_t = smoothstep(160.0, 680.0, dist) * (0.45 + 0.55 * smoothstep(-6.0, 46.0, v_world.y));
	float sun_facing = clamp(dot(normalize(sun_dir), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	vec3 haze_col = ridge_haze_color * (0.92 + 0.12 * sun_facing);
	col = mix(col, haze_col, clamp(ridge_t * ridge_haze_strength, 0.0, 0.62));

	// Distance-faded surface micro-normals (zero noise at horizon)
	float nrm_fade = 1.0 - smoothstep(45.0, 220.0, dist);
	vec3 n_floor = texture(tex_floor_nor, wuv * 1.4).rgb;
	vec3 n_cliff = texture(tex_cliff_nor, v_world.xz * 0.09 + vec2(v_world.y * 0.06, 0.0)).rgb;
	vec3 n_blend = mix(n_floor, n_cliff, rock_w);
	float nrm_keep = clamp(nrm_fade * (1.0 - max(wet_shore, puddle_w) * 0.65), 0.0, 1.0);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n_blend, nrm_keep);
	NORMAL_MAP_DEPTH = 0.75;

	float base_rough = mix(0.86, 0.96, slope);
	base_rough = mix(base_rough, 0.44, wet_shore * 0.65);
	base_rough = mix(base_rough, 0.14, puddle_w * 0.85);

	ALBEDO = col;
	ROUGHNESS = base_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.13, 0.52, puddle_w) + wet_shore * 0.10;
}
