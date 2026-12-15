shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// AAA PC-grade procedural PBR surface weathering, micro-relief normal bump,
// vertical rain/rust streaks, edge wear, top snow dusting, and ground-contact AO
// for vertex-coloured and batched props (tents, barriers, concrete shelters,
// crates, wrecks, watchtowers). Zero texture fetches -> single-draw MultiMesh.

uniform float roughness_base : hint_range(0.1, 1.0) = 0.84;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.05;
uniform float specular_base : hint_range(0.0, 1.0) = 0.30;
uniform float grain_strength : hint_range(0.0, 0.4) = 0.18;
uniform float micro_normal_strength : hint_range(0.0, 0.5) = 0.16;
uniform float grime_height : hint_range(0.1, 2.5) = 0.85;
uniform float grime_strength : hint_range(0.0, 0.85) = 0.48;
uniform vec3 grime_tint : source_color = vec3(0.22, 0.19, 0.14);
uniform float streak_strength : hint_range(0.0, 0.5) = 0.20;
uniform float edge_wear_strength : hint_range(0.0, 0.35) = 0.12;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform bool use_heightmap = false;
uniform sampler2D terrain_height_tex : filter_linear, repeat_disable;
uniform float terrain_half_extent = 480.0;
uniform float flat_ground_y = 0.0;
uniform float height_min = -16.0;
uniform float height_span = 64.0;

varying vec3 v_world;
varying vec3 v_local;
varying vec3 v_world_normal;
varying vec4 v_color;

float _hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float _noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(_hash21(i), _hash21(i + vec2(1.0, 0.0)), u.x),
			mix(_hash21(i + vec2(0.0, 1.0)), _hash21(i + vec2(1.0, 1.0)), u.x),
			u.y);
}

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	vec2 wp = v_world.xz + vec2(v_world.y * 0.65, -v_world.y * 0.45);
	float n_macro = _noise2(wp * 0.32);
	float n_broad = _noise2(wp * 1.15);
	float n_fine = _noise2(wp * 6.8 + vec2(11.3, 7.1));
	float n_micro = _noise2(wp * 19.5 + vec2(3.7, 17.9));

	// Subtle warm/cool mineral variation so large props never look plastic
	vec3 tone_shift = mix(vec3(0.93, 0.95, 1.0), vec3(1.06, 1.02, 0.94), n_macro);
	float wear = mix(1.0 - grain_strength, 1.0 + grain_strength,
			clamp(n_broad * 0.50 + n_fine * 0.35 + n_micro * 0.15, 0.0, 1.0));
	vec3 col = v_color.rgb * tone_shift * wear;

	// Vertical rain / rust / soot drip streaks on side faces
	float side_fac = smoothstep(0.84, 0.22, abs(v_world_normal.y));
	float streak_n = _noise2(vec2((v_world.x + v_world.z) * 2.6, v_world.y * 0.35));
	float streak_mask = smoothstep(0.58, 0.86, streak_n) * side_fac * streak_strength;
	col = mix(col, col * vec3(0.52, 0.46, 0.38), streak_mask);

	// Subtle sunlit upper-bevel edge wear (faded paint / chipped concrete corners)
	float up_bevel = smoothstep(0.25, 0.78, v_world_normal.y) * smoothstep(0.45, 0.85, n_fine);
	col = mix(col, mix(col, vec3(0.84, 0.82, 0.78), 0.38), up_bevel * edge_wear_strength);

	// Bottom contact splash + AO near the ground plane (heightmap-aware after batching)
	float rel_y = v_local.y;
	if (use_heightmap) {
		vec2 h_uv = clamp(v_world.xz / (terrain_half_extent * 2.0) + vec2(0.5), vec2(0.002), vec2(0.998));
		float ground_y = flat_ground_y + height_min + texture(terrain_height_tex, h_uv).r * height_span;
		rel_y = v_world.y - ground_y;
	}
	float base_fac = 1.0 - smoothstep(-0.08, max(grime_height, 0.2), rel_y + (n_fine - 0.5) * 0.26);
	float grime = clamp(base_fac * (0.45 + 0.55 * side_fac) * grime_strength, 0.0, 0.88);
	col = mix(col, col * grime_tint * 1.42, grime);

	// Optional world-normal snow/frost dusting on top surfaces for winter maps
	float snow_mask = 0.0;
	if (snow_amount > 0.01) {
		float up = smoothstep(0.48, 0.82, v_world_normal.y + (n_broad - 0.5) * 0.28);
		snow_mask = clamp(up * snow_amount * (0.72 + 0.28 * n_fine), 0.0, 0.92);
		vec3 snow_col = mix(vec3(0.82, 0.87, 0.94), vec3(0.95, 0.97, 1.0), n_micro);
		col = mix(col, snow_col, snow_mask);
	}

	// Procedural micro-relief normal perturbation (zero texture reads, huge close-up depth)
	float h0 = n_fine * 0.65 + n_micro * 0.35;
	float hx = _noise2((wp + vec2(0.06, 0.0)) * 6.8 + vec2(11.3, 7.1)) * 0.65
			+ _noise2((wp + vec2(0.06, 0.0)) * 19.5 + vec2(3.7, 17.9)) * 0.35;
	float hz = _noise2((wp + vec2(0.0, 0.06)) * 6.8 + vec2(11.3, 7.1)) * 0.65
			+ _noise2((wp + vec2(0.0, 0.06)) * 19.5 + vec2(3.7, 17.9)) * 0.35;
	float bump_amp = micro_normal_strength * (1.0 - snow_mask * 0.65);
	vec3 wn = normalize(v_world_normal + vec3((h0 - hx) * bump_amp * 2.2, 0.0, (h0 - hz) * bump_amp * 2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	ALBEDO = col;
	AO = clamp((1.0 - grime * 0.56) * (1.0 - streak_mask * 0.35) * (0.90 + 0.10 * n_fine), 0.28, 1.0);
	AO_LIGHT_AFFECT = 0.68;
	float rgh = roughness_base + (n_fine - 0.5) * 0.16 + (n_broad - 0.5) * 0.08
			- grime * 0.22 - up_bevel * edge_wear_strength * 0.18;
	rgh = mix(rgh, 0.52 + n_micro * 0.14, snow_mask);
	ROUGHNESS = clamp(rgh, 0.18, 0.98);
	METALLIC = clamp(metallic_base * (1.0 - grime * 0.70) * (1.0 - snow_mask)
			+ up_bevel * edge_wear_strength * 0.20, 0.0, 0.90);
	SPECULAR = mix(mix(specular_base, 0.56, grime * 0.60), 0.48, snow_mask);
}
