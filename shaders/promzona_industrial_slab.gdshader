shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Mobile-safe weathered industrial concrete slab shader for Promzona / Plavni (iOS Metal).
// - Reuses existing concrete albedo/normal textures (zero extra VRAM textures).
// - Precast 6 m slab expansion joints + subtle cracks & slab-to-slab tonal variation.
// - Damp dark stains & shallow reflective puddles (roughness 0.09-0.15) on horizontal slabs.
// - Matte rusted iron-oxide runoff streaks & damp waterline grime on vertical piers/walls.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = true;
uniform bool has_normal_tex = false;
uniform bool use_planar_xz = true;

uniform vec4 albedo_color : source_color = vec4(0.76, 0.76, 0.74, 1.0);
uniform float uv_scale = 0.16;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.86;
uniform float specular_base : hint_range(0.0, 1.0) = 0.16;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.85;

uniform float slab_size : hint_range(2.0, 12.0) = 6.0;
uniform float joint_strength : hint_range(0.0, 1.0) = 0.78;
uniform float rust_strength : hint_range(0.0, 1.0) = 0.52;
uniform float damp_strength : hint_range(0.0, 1.0) = 0.56;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float base_ground_y = 1.2;
uniform float grime_height : hint_range(0.3, 4.0) = 1.55;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.58;

varying vec3 v_world;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
			u.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = use_planar_xz ? (v_world.xz * uv_scale) : (UV * uv_scale);
	vec3 tex_alb = vec3(1.0);
	if (has_albedo_tex) {
		tex_alb = texture(albedo_tex, uv).rgb;
	}
	vec3 base = tex_alb * albedo_color.rgb;

	// Subtle cool-industrial desaturation before AgX.
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(vec3(luma), base, 0.74);

	float up_fac = smoothstep(0.45, 0.85, v_world_normal.y);
	float wall_fac = 1.0 - up_fac;

	vec2 var_p = v_world.xz + vec2(v_world.y * 0.32, -v_world.y * 0.27);
	float n_macro = vnoise2(var_p * 0.11);
	float n_med = vnoise2(var_p * 0.34 + vec2(13.1, 7.7));
	float n_fine = vnoise2(var_p * 1.45 + vec2(-4.2, 19.3));

	base *= mix(0.86, 1.12, n_macro * 0.62 + n_med * 0.38);

	// ---- Precast concrete slab joints & subtle cracks on horizontal slabs ----
	vec2 cell_coord = v_world.xz / max(slab_size, 0.5);
	vec2 cell_id = floor(cell_coord);
	vec2 cell_f = fract(cell_coord);
	float edge_d = min(min(cell_f.x, 1.0 - cell_f.x), min(cell_f.y, 1.0 - cell_f.y));
	float joint_w = 0.022 + (n_fine - 0.5) * 0.012;
	float joint_mask = (1.0 - smoothstep(0.004, max(joint_w, 0.010), edge_d)) * up_fac * joint_strength;
	float slab_tone = mix(0.91, 1.08, hash21(cell_id));
	base *= mix(1.0, slab_tone, up_fac * 0.72);
	base = mix(base, base * vec3(0.32, 0.31, 0.28), joint_mask * 0.88);

	// Hairline diagonal crack noise inside slabs.
	float crack_n = abs(vnoise2(v_world.xz * 0.48 + vec2(n_med * 0.55)) - 0.5);
	float crack_mask = (1.0 - smoothstep(0.008, 0.026, crack_n)) * up_fac * joint_strength * 0.55 * smoothstep(0.35, 0.75, n_macro);
	base = mix(base, base * vec3(0.38, 0.36, 0.33), crack_mask);

	// ---- Damp stains & shallow reflective puddles on horizontal slabs --------
	float damp_amt = clamp(damp_strength + rain_wetness * 0.38, 0.0, 0.95);
	float damp_noise = n_macro * 0.48 + n_med * 0.34 + n_fine * 0.18;
	float joint_pool = smoothstep(0.09, 0.0, edge_d) * 0.18;
	float damp_raw = smoothstep(mix(0.68, 0.42, damp_amt), mix(0.84, 0.62, damp_amt), damp_noise + joint_pool);
	float damp_rim = damp_raw * up_fac;
	float damp_core = smoothstep(0.42, 0.82, damp_raw) * up_fac;
	base *= mix(1.0, 0.72, damp_rim * 0.65);
	base = mix(base, base * vec3(0.54, 0.56, 0.57), damp_core * 0.85);

	// ---- Rusted runoff streaks (vertical) & joint bleed (horizontal) ---------
	float n_drip = vnoise2(vec2((v_world.x + v_world.z) * 1.15, v_world.y * 0.24));
	float n_drip2 = vnoise2(vec2((v_world.x - v_world.z) * 2.1, v_world.y * 0.42 + 4.3));
	float rust_drip = smoothstep(0.48, 0.84, n_drip * 0.64 + n_drip2 * 0.36) * wall_fac * rust_strength;
	float rust_bleed = smoothstep(0.46, 0.80, n_med * 0.65 + n_fine * 0.35)
			* smoothstep(0.14, 0.0, edge_d) * up_fac * rust_strength * 0.95;
	float rust_patch = smoothstep(0.64, 0.90, n_macro * 0.55 + n_fine * 0.45) * up_fac * rust_strength * 0.42;
	float rust_mask = clamp(max(rust_drip, max(rust_bleed, rust_patch)), 0.0, 0.88);
	vec3 rust_col = mix(vec3(0.42, 0.19, 0.08), vec3(0.24, 0.11, 0.06), n_drip2);
	base = mix(base, rust_col, rust_mask * 0.84);

	// ---- Bottom damp marsh/waterline grime on vertical piers & walls ---------
	float h_above = v_world.y - base_ground_y;
	float h_cut = grime_height + (n_drip - 0.5) * 0.48 + (n_macro - 0.5) * 0.24;
	float grime_band = (1.0 - smoothstep(-0.15, max(h_cut, 0.30), h_above))
			* smoothstep(-1.2, -0.05, h_above);
	float grime = clamp(grime_band * wall_fac * grime_strength, 0.0, 0.90);
	vec3 grime_tint = mix(vec3(0.12, 0.14, 0.10), vec3(0.18, 0.17, 0.13), n_med);
	base = mix(base, grime_tint, grime * 0.72);

	ALBEDO = base;

	float rough = roughness_base + (n_fine - 0.5) * 0.10;
	rough = mix(rough, 0.95, joint_mask * 0.65);
	rough = mix(rough, 0.38, damp_rim * 0.75);
	rough = mix(rough, mix(0.15, 0.09, clamp(damp_core + rain_wetness * 0.4, 0.0, 1.0)), damp_core * 0.92);
	rough = mix(rough, 0.32, grime * 0.78);
	// Matte powdery iron-oxide rust contrasts strongly against glossy damp stains.
	rough = mix(rough, 0.90, rust_mask * (1.0 - damp_core * 0.55));
	ROUGHNESS = clamp(rough, 0.08, 0.98);
	METALLIC = 0.0;
	SPECULAR = mix(mix(specular_base, 0.86, damp_core * 0.92), 0.14, rust_mask * (1.0 - damp_core * 0.5));
	AO = clamp((1.0 - joint_mask * 0.42 - crack_mask * 0.32 - grime * 0.40) * (0.90 + 0.10 * n_med), 0.25, 1.0);
	AO_LIGHT_AFFECT = 0.65;

	if (has_normal_tex) {
		vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
		n.xy *= normal_strength * (1.0 - damp_core * 0.82);
		n.z = max(n.z, 0.25);
		NORMAL_MAP = normalize(n) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 1.05;
	}
}
