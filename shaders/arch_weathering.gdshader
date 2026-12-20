shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// AAA PC-grade architectural weathering shader for concrete, brick and plaster:
//   * bottom ~1.55 m plinth dampness & earth splash derived from terrain height
//   * vertical rain/soot/rust drip streaks down facades
//   * world-space multi-scale albedo & micro-normal relief so facades never tile
//   * optional world-normal snow/frost dusting on ledges, roofs, and sills
//   * single-sample box-projected UVs with textureGrad (no 3x triplanar tax on iOS)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terrain_height_tex : filter_linear, repeat_disable;

uniform bool has_albedo_tex = true;
uniform bool has_normal_tex = false;
uniform bool has_rough_tex = false;
uniform bool has_ao_tex = false;
uniform bool use_triplanar = true;
uniform bool use_vertex_color = false;
uniform bool use_heightmap = false;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float uv_scale = 0.22;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.0;
uniform float specular_base : hint_range(0.0, 1.0) = 0.28;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.65;

uniform float flat_ground_y = 0.0;
uniform float terrain_half_extent = 192.0;
uniform float height_min = -16.0;
uniform float height_span = 64.0;
uniform float grime_height : hint_range(0.2, 4.0) = 1.65;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.48;
uniform vec3 grime_color : source_color = vec3(0.20, 0.18, 0.14);
uniform float micro_var_strength : hint_range(0.0, 0.4) = 0.15;
uniform float streak_strength : hint_range(0.0, 0.5) = 0.22;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float rust_streak_strength : hint_range(0.0, 1.0) = 0.0;
uniform float damp_stain_strength : hint_range(0.0, 1.0) = 0.0;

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
	vec2 sample_uv = UV * uv_scale;
	vec2 dux = dFdx(UV) * uv_scale;
	vec2 duy = dFdy(UV) * uv_scale;
	int axis = 1; // 0 = X wall, 1 = Y roof/floor, 2 = Z wall
	vec3 an = abs(v_world_normal);
	if (use_triplanar) {
		vec3 dpx = dFdx(v_world) * uv_scale;
		vec3 dpy = dFdy(v_world) * uv_scale;
		if (an.y >= max(an.x, an.z)) {
			sample_uv = v_world.xz * uv_scale;
			dux = dpx.xz;
			duy = dpy.xz;
			axis = 1;
		} else if (an.x >= an.z) {
			sample_uv = vec2(v_world.z, -v_world.y) * uv_scale;
			dux = vec2(dpx.z, -dpx.y);
			duy = vec2(dpy.z, -dpy.y);
			axis = 0;
		} else {
			sample_uv = vec2(v_world.x, -v_world.y) * uv_scale;
			dux = vec2(dpx.x, -dpx.y);
			duy = vec2(dpy.x, -dpy.y);
			axis = 2;
		}
	}

	vec3 tex_alb = vec3(1.0);
	if (has_albedo_tex) {
		tex_alb = textureGrad(albedo_tex, sample_uv, dux, duy).rgb;
	}
	vec3 base = tex_alb * albedo_color.rgb;
	if (use_vertex_color) {
		base *= v_vert_col.rgb;
	}

	// Multi-scale weathering variation (large plaster/concrete patches + fine dirt + rain streaks)
	vec2 var_p = v_world.xz + vec2(v_world.y * 0.45, -v_world.y * 0.35);
	float n_macro = vnoise2(var_p * 0.14);
	float n_drip = vnoise2(vec2((v_world.x + v_world.z) * 1.35, v_world.y * 0.36));
	float n_micro = vnoise2(var_p * 4.8 + vec2(7.3, 13.1));
	vec3 warm_shift = mix(vec3(0.93, 0.95, 1.00), vec3(1.07, 1.03, 0.94), n_macro);
	float lum_mod = mix(1.0 - micro_var_strength, 1.0 + micro_var_strength,
			clamp(n_macro * 0.52 + n_drip * 0.30 + n_micro * 0.18, 0.0, 1.0));
	base *= warm_shift * lum_mod;

	// Vertical water / soot drip streaks on vertical walls
	float wall_fac = smoothstep(0.84, 0.26, an.y);
	float streak = smoothstep(0.56, 0.86, n_drip) * wall_fac * streak_strength;
	base = mix(base, base * vec3(0.54, 0.50, 0.44), streak);

	// Bottom ~1.65 m wall grime & damp splash relative to terrain/street surface
	float ground_y = flat_ground_y;
	if (use_heightmap) {
		vec2 huv = clamp((v_world.xz / max(terrain_half_extent * 2.0, 1.0)) + 0.5,
				vec2(0.002), vec2(0.998));
		ground_y = flat_ground_y + height_min + texture(terrain_height_tex, huv).r * height_span;
	}
	float h_above = v_world.y - ground_y;
	float h_cut = grime_height + (n_drip - 0.5) * 0.58 + (n_macro - 0.5) * 0.28;
	float base_band = (1.0 - smoothstep(-0.18, max(h_cut, 0.25), h_above))
			* smoothstep(-1.2, -0.05, h_above);
	float grime = clamp(base_band * wall_fac * grime_strength, 0.0, 0.92);
	base = mix(base, base * grime_color * 1.44, grime);

	// Optional iron-oxide rust drip streaks & dark damp concrete stains (Promzona)
	float rust_mask = 0.0;
	if (rust_streak_strength > 0.01) {
		float n_rust = vnoise2(vec2((v_world.x + v_world.z) * 1.15, v_world.y * 0.22)) * 0.62
				+ vnoise2(vec2((v_world.x - v_world.z) * 2.2, v_world.y * 0.44 + 3.7)) * 0.38;
		rust_mask = clamp(smoothstep(0.46, 0.80, n_rust) * wall_fac * rust_streak_strength, 0.0, 0.86);
		vec3 rust_col = mix(vec3(0.42, 0.18, 0.07), vec3(0.24, 0.10, 0.05), n_macro);
		base = mix(base, rust_col, rust_mask * 0.82);
	}
	float damp_mask = 0.0;
	if (damp_stain_strength > 0.01) {
		float n_damp = vnoise2(var_p * 0.22 + vec2(9.1, 4.3)) * 0.60 + n_macro * 0.40;
		float low_wall = 1.0 - smoothstep(0.2, 4.5, h_above);
		float damp_geo = max(low_wall * wall_fac, smoothstep(0.50, 0.82, an.y));
		damp_mask = clamp(smoothstep(0.44, 0.78, n_damp) * damp_geo * damp_stain_strength, 0.0, 0.84);
		base = mix(base, base * vec3(0.56, 0.57, 0.56), damp_mask * 0.82);
	}

	// Optional snow / frost dusting on roofs, ledges, and upward-facing masonry
	float snow_mask = 0.0;
	if (snow_amount > 0.01) {
		float up_s = smoothstep(0.45, 0.80, v_world_normal.y + (n_macro - 0.5) * 0.30);
		snow_mask = clamp(up_s * snow_amount * (0.74 + 0.26 * n_micro), 0.0, 0.92);
		vec3 snow_col = mix(vec3(0.82, 0.87, 0.94), vec3(0.95, 0.97, 1.0), n_micro);
		base = mix(base, snow_col, snow_mask);
	}

	ALBEDO = base;

	float r = roughness_base;
	if (has_rough_tex) {
		r = mix(roughness_base * 0.55, roughness_base, textureGrad(rough_tex, sample_uv, dux, duy).r);
	}
	r = r + (n_micro - 0.5) * 0.10 - streak * 0.12;
	r = mix(r, 0.34, grime * 0.72);
	r = mix(r, mix(0.26, 0.16, damp_mask), damp_mask * 0.82);
	r = mix(r, 0.90, rust_mask * (1.0 - damp_mask * 0.45));
	r = mix(r, 0.50 + n_micro * 0.14, snow_mask);
	ROUGHNESS = clamp(r, 0.15, 0.98);
	METALLIC = metallic_base * (1.0 - snow_mask);
	SPECULAR = mix(mix(mix(specular_base, 0.58, grime * 0.62), 0.78, damp_mask * 0.85), 0.48, snow_mask);

	float ao_val = 1.0;
	if (has_ao_tex) {
		ao_val = mix(1.0, textureGrad(ao_tex, sample_uv, dux, duy).r, ao_strength);
	}
	AO = clamp(ao_val * (1.0 - grime * 0.44) * (1.0 - streak * 0.30) * (0.92 + 0.08 * n_micro), 0.24, 1.0);
	AO_LIGHT_AFFECT = 0.68;

	if (has_normal_tex) {
		vec3 tn = textureGrad(normal_tex, sample_uv, dux, duy).rgb * 2.0 - 1.0;
		tn.xy *= normal_strength * (1.0 - snow_mask * 0.55);
		if (use_triplanar) {
			vec3 wn = v_world_normal;
			if (axis == 1) {
				wn = normalize(wn + vec3(tn.x, 0.0, tn.y));
			} else if (axis == 0) {
				wn = normalize(wn + vec3(0.0, -tn.y, tn.x));
			} else {
				wn = normalize(wn + vec3(tn.x, -tn.y, 0.0));
			}
			NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		} else {
			NORMAL_MAP = normalize(tn) * 0.5 + 0.5;
			NORMAL_MAP_DEPTH = clamp(normal_strength * (1.0 - snow_mask * 0.55), 0.2, 1.8);
		}
	} else {
		// Procedural surface micro-relief even on meshes without a normal texture
		float h0 = n_micro;
		float hx = vnoise2((var_p + vec2(0.08, 0.0)) * 4.8 + vec2(7.3, 13.1));
		float hz = vnoise2((var_p + vec2(0.0, 0.08)) * 4.8 + vec2(7.3, 13.1));
		vec3 wn = normalize(v_world_normal + vec3((h0 - hx) * 0.22, 0.0, (h0 - hz) * 0.22));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
}
