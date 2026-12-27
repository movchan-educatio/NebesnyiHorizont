shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Ruins-specific two-sided weathering shader (iOS Metal 60 FPS).
// - Preserves 100% authored GLB UVs (TEXCOORD_0): NO triplanar override, NO snow wash.
// - Lower 1.2 m ground dirt & contact darkening gradient on vertical masonry walls.
// - Vertical rain/soot drip streaks and subtle multi-scale tonal breakup.
// - Per-material saturation control to tame oversaturated brick/roof under AgX on Metal.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_albedo_tex = true;
uniform bool has_normal_tex = false;
uniform bool has_rough_tex = false;
uniform bool use_vertex_color = true;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float saturation_scale : hint_range(0.0, 1.5) = 0.72;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.0;
uniform float specular_base : hint_range(0.0, 1.0) = 0.16;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;

uniform float flat_ground_y = 0.0;
uniform float grime_height : hint_range(0.2, 3.0) = 1.20;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.62;
uniform vec3 grime_color : source_color = vec3(0.22, 0.19, 0.16);
uniform float streak_strength : hint_range(0.0, 0.5) = 0.20;
uniform float macro_var_strength : hint_range(0.0, 0.3) = 0.12;

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec4 v_vert_col;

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
	v_vert_col = COLOR;
}

void fragment() {
	vec3 tex_alb = vec3(1.0);
	if (has_albedo_tex) {
		tex_alb = texture(albedo_tex, UV).rgb;
	}
	vec3 base = tex_alb * albedo_color.rgb;
	if (use_vertex_color) {
		vec3 vc = max(v_vert_col.rgb, vec3(0.46));
		base *= mix(vec3(1.0), vc, 0.72);
	}

	// Tame oversaturated orange brick / rust before AgX tonemapping.
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(vec3(luma), base, saturation_scale);

	// World-space tonal breakup and vertical rain/soot drip streaks.
	vec2 var_p = v_world.xz + vec2(v_world.y * 0.42, -v_world.y * 0.34);
	float n_macro = vnoise2(var_p * 0.14);
	float n_drip = vnoise2(vec2((v_world.x + v_world.z) * 1.25, v_world.y * 0.34));
	float n_splash = vnoise2(vec2((v_world.x - v_world.z) * 2.4, v_world.y * 1.6));

	vec3 tone_shift = mix(vec3(0.95, 0.96, 1.00), vec3(1.04, 1.02, 0.96), n_macro);
	float lum_mod = mix(1.0 - macro_var_strength, 1.0 + macro_var_strength,
			clamp(n_macro * 0.56 + n_drip * 0.28 + n_splash * 0.16, 0.0, 1.0));
	base *= tone_shift * lum_mod;

	float wall_fac = smoothstep(0.84, 0.28, abs(v_world_normal.y));
	float streak = smoothstep(0.56, 0.86, n_drip) * wall_fac * streak_strength;
	base = mix(base, base * vec3(0.54, 0.51, 0.48), streak);

	// Lower 1.2 m ground dirt splash gradient + contact darkening on wall bases.
	float h_above = v_world.y - flat_ground_y;
	float h_cut = grime_height + (n_drip - 0.5) * 0.42 + (n_macro - 0.5) * 0.22;
	float dirt_grad = (1.0 - smoothstep(-0.10, max(h_cut, 0.25), h_above))
			* smoothstep(-0.85, -0.02, h_above);
	float dirt_mask = clamp(dirt_grad * wall_fac * grime_strength, 0.0, 0.90);
	float contact_ao = (1.0 - smoothstep(0.0, 0.38, h_above)) * wall_fac * 0.42;
	vec3 dirt_tint = mix(grime_color * 0.85, grime_color * 1.18, n_macro);
	base = mix(base, dirt_tint, dirt_mask * 0.76);
	base *= (1.0 - contact_ao * 0.45);

	ALBEDO = base;

	float r = roughness_base;
	if (has_rough_tex) {
		r = mix(roughness_base * 0.72, roughness_base, texture(rough_tex, UV).r);
	}
	r = r + (n_splash - 0.5) * 0.08;
	// Keep ground dirt splash strictly matte dry earth (never glossy plastic).
	r = mix(r, 0.95, dirt_mask * 0.85);
	ROUGHNESS = clamp(r, 0.25, 0.98);
	METALLIC = metallic_base * (1.0 - dirt_mask * 0.7);
	SPECULAR = mix(specular_base, 0.12, dirt_mask);
	AO = clamp((1.0 - dirt_mask * 0.35 - contact_ao * 0.50) * (1.0 - streak * 0.25), 0.28, 1.0);
	AO_LIGHT_AFFECT = 0.65;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
}
