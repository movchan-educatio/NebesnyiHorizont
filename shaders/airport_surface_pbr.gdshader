shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Phase 2.2 Airport mobile PBR surface shader (iOS Metal, 60 FPS).
// Reuses existing ASTC-compressed maps/airport_new/textures/* (0 MB extra VRAM).
// - Planar XZ sampling (1x tex fetch) for ground surfaces (ApronSlab/Asphalt/Steppe).
// - Box-projected world triplanar for vertical architecture/hangars so corrugated
//   steel ribs and concrete grain always align cleanly along world axes.
// - Procedural 6m concrete slab expansion joints, per-slab tonal breakup, hairline
//   fracture cracks, organic reflective puddles (roughness 0.06-0.09), lower-1.25m
//   wall ground grime, painted metal wear, and seamless steppe horizon aerial fade.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool use_planar_xz = true;
uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float uv_scale : hint_range(0.005, 2.0) = 0.25;
uniform float saturation_scale : hint_range(0.0, 1.5) = 1.0;

uniform float roughness_base : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.0;
uniform float specular_base : hint_range(0.0, 1.0) = 0.16;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.78;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.55;

uniform float macro_var_strength : hint_range(0.0, 0.45) = 0.16;
uniform float expansion_joint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float slab_size : hint_range(1.0, 24.0) = 6.0;
uniform float crack_strength : hint_range(0.0, 1.0) = 0.0;

uniform float puddle_strength : hint_range(0.0, 1.0) = 0.0;
uniform float puddle_roughness : hint_range(0.02, 0.25) = 0.07;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

uniform float wall_grime_strength : hint_range(0.0, 1.0) = 0.0;
uniform float flat_ground_y = 0.35;
uniform float grime_height : hint_range(0.2, 4.0) = 1.25;
uniform vec3 grime_color : source_color = vec3(0.20, 0.19, 0.17);

uniform float metal_wear_strength : hint_range(0.0, 1.0) = 0.0;

uniform float horizon_haze_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 horizon_haze_color : source_color = vec3(0.76, 0.82, 0.88);
uniform float haze_start : hint_range(100.0, 2000.0) = 620.0;
uniform float haze_end : hint_range(400.0, 4000.0) = 2500.0;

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

vec2 rot_uv(vec2 p) {
	return vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);
}

float fbm3(vec2 p) {
	float v = value_noise(p) * 0.56;
	v += value_noise(p * 2.13 + vec2(17.4, -11.8)) * 0.29;
	v += value_noise(p * 4.41 + vec2(-9.7, 23.1)) * 0.15;
	return v;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float view_dist = length(v_world - CAMERA_POSITION_WORLD);

	// Dual-scale mobile-safe value noise to kill tiling from 30-200 m altitude.
	float macro_a = value_noise(v_world.xz * 0.017);
	float macro_b = value_noise(v_world.xz * 0.0046 + vec2(37.2, 11.9));
	float macro_comb = macro_a * 0.58 + macro_b * 0.42;
	float tile_far = smoothstep(24.0, 140.0, view_dist);

	vec3 tex_alb = vec3(1.0);
	vec3 tex_orm = vec3(1.0, 0.85, 0.0);
	vec3 n_off = vec3(0.0);

	if (use_planar_xz) {
		vec2 uv_xz = v_world.xz * uv_scale;
		vec2 uv_xz_far = rot_uv(v_world.xz) * (uv_scale * 0.37) + vec2(11.3, -7.1);
		float blend_far = 0.28 + 0.34 * tile_far;
		tex_alb = mix(texture(albedo_tex, uv_xz).rgb, texture(albedo_tex, uv_xz_far).rgb, blend_far);
		if (has_orm_tex) {
			tex_orm = texture(orm_tex, uv_xz).rgb;
		}
		if (has_normal_tex) {
			vec3 n_ts = texture(normal_tex, uv_xz).rgb * 2.0 - 1.0;
			n_off = vec3(n_ts.x, 0.0, n_ts.y);
		}
	} else {
		vec3 bw = pow(abs(wn), vec3(4.0));
		bw /= max(bw.x + bw.y + bw.z, 0.0001);
		vec2 uv_x = vec2(v_world.z, v_world.y) * uv_scale;
		vec2 uv_y = vec2(v_world.x, v_world.z) * uv_scale;
		vec2 uv_y_far = rot_uv(v_world.xz) * (uv_scale * 0.36) + vec2(8.7, -13.2);
		vec2 uv_z = vec2(v_world.x, v_world.y) * uv_scale;

		// Dual-scale rotated roof/slab top sampling eliminates checkerboard roof tiling.
		vec3 alb_y = mix(texture(albedo_tex, uv_y).rgb, texture(albedo_tex, uv_y_far).rgb, 0.34 + 0.34 * tile_far);
		tex_alb = texture(albedo_tex, uv_x).rgb * bw.x
				+ alb_y * bw.y
				+ texture(albedo_tex, uv_z).rgb * bw.z;
		if (has_orm_tex) {
			tex_orm = texture(orm_tex, uv_x).rgb * bw.x
					+ texture(orm_tex, uv_y).rgb * bw.y
					+ texture(orm_tex, uv_z).rgb * bw.z;
		}
		if (has_normal_tex) {
			vec3 nx = texture(normal_tex, uv_x).rgb * 2.0 - 1.0;
			vec3 ny = texture(normal_tex, uv_y).rgb * 2.0 - 1.0;
			vec3 nz = texture(normal_tex, uv_z).rgb * 2.0 - 1.0;
			n_off = vec3(
					nz.x * bw.z + ny.x * bw.y,
					nx.y * bw.x + nz.y * bw.z,
					nx.x * bw.x + ny.y * bw.y);
		}
	}

	vec3 base = tex_alb * albedo_color.rgb;
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(vec3(luma), base, saturation_scale);

	// Macro tonal & subtle temperature variation across large expanses.
	float lum_mod = mix(1.0 - macro_var_strength, 1.0 + macro_var_strength, macro_comb);
	vec3 hue_shift = mix(vec3(0.96, 0.98, 1.03), vec3(1.04, 1.01, 0.95), macro_b);
	base *= lum_mod * hue_shift;

	float ao_out = mix(1.0, clamp(tex_orm.r, 0.35, 1.0), ao_strength);
	float rough_out = roughness_base;
	if (has_orm_tex) {
		rough_out = clamp(mix(roughness_base * 0.84, roughness_base * 1.12, tex_orm.g), 0.12, 0.98);
	}
	float metal_out = metallic_base;
	float spec_out = specular_base;
	float nrm_depth = normal_strength;

	// ---- Concrete expansion joints & hairline fracture cracks --------------
	float flat_top = smoothstep(0.65, 0.94, wn.y);
	if (expansion_joint_strength > 0.01 && flat_top > 0.01) {
		float detail_fade = 1.0 - smoothstep(140.0, 320.0, view_dist);
		vec2 slab_uv = v_world.xz / max(slab_size, 1.0);
		vec2 slab_id = floor(slab_uv);
		vec2 slab_f = fract(slab_uv);
		float d_edge = min(min(slab_f.x, 1.0 - slab_f.x), min(slab_f.y, 1.0 - slab_f.y)) * slab_size;

		// Subtle per-slab tonal variation so concrete apron reads as individual poured slabs.
		float s_rnd = hash12(slab_id);
		base *= mix(0.93, 1.06, s_rnd);

		// Crisp dark bitumen joint seam + faint worn edge bevel.
		float seam = (1.0 - smoothstep(0.025, 0.085, d_edge)) * expansion_joint_strength * flat_top * detail_fade;
		float wear = (1.0 - smoothstep(0.085, 0.30, d_edge)) * expansion_joint_strength * flat_top * detail_fade;
		base = mix(base, vec3(0.075, 0.074, 0.072), seam * 0.78);
		base *= mix(1.0, 0.91, wear * 0.55);
		ao_out *= (1.0 - seam * 0.42);
		rough_out = mix(rough_out, 0.94, seam * 0.65);
		nrm_depth *= (1.0 - seam * 0.45);
	}

	if (crack_strength > 0.01 && flat_top > 0.01) {
		float crack_fade = 1.0 - smoothstep(75.0, 185.0, view_dist);
		if (crack_fade > 0.01) {
			float cn1 = value_noise(v_world.xz * 0.24 + vec2(macro_a * 2.1, macro_b * 1.7));
			float cn2 = value_noise(v_world.xz * 0.85 + vec2(17.3, -9.4));
			float ridge = 1.0 - abs(cn1 * 2.0 - 1.0);
			float ridge_fine = 1.0 - abs(cn2 * 2.0 - 1.0);
			float patch_mask = smoothstep(0.40, 0.78, value_noise(v_world.xz * 0.055 + vec2(5.2, 13.1)));
			float crack_mask = smoothstep(0.92, 0.985, ridge * 0.78 + ridge_fine * 0.22)
					* patch_mask * crack_strength * flat_top * crack_fade;

			// Faint longitudinal asphalt paving lane seam when there are no slab joints.
			float lane_seam = 0.0;
			if (expansion_joint_strength < 0.01) {
				float lz = abs(fract((v_world.z + 675.0) / 7.5) - 0.5) * 7.5;
				lane_seam = (1.0 - smoothstep(0.03, 0.14, lz)) * 0.26 * crack_strength * flat_top * crack_fade;
			}
			float c_tot = clamp(crack_mask + lane_seam, 0.0, 0.88);
			base = mix(base, vec3(0.06, 0.06, 0.065), c_tot * 0.72);
			ao_out *= (1.0 - crack_mask * 0.35);
			rough_out = mix(rough_out, 0.95, crack_mask * 0.50);
		}
	}

	// ---- Lower-1.25m ground grime + vertical rain drip streaks -------------
	if (wall_grime_strength > 0.01) {
		float wall_fac = smoothstep(0.82, 0.28, abs(wn.y));
		float n_drip = value_noise(vec2((v_world.x + v_world.z) * 1.15, v_world.y * 0.30));
		float n_splash = value_noise(vec2((v_world.x - v_world.z) * 2.1, v_world.y * 1.4));
		float streak = smoothstep(0.58, 0.88, n_drip) * wall_fac * wall_grime_strength * 0.38;
		base = mix(base, base * vec3(0.58, 0.56, 0.54), streak);

		float h_above = v_world.y - flat_ground_y;
		float h_cut = grime_height + (n_drip - 0.5) * 0.45 + (macro_a - 0.5) * 0.22;
		float dirt_grad = (1.0 - smoothstep(-0.10, max(h_cut, 0.25), h_above))
				* smoothstep(-0.85, -0.02, h_above);
		float dirt_mask = clamp(dirt_grad * wall_fac * wall_grime_strength, 0.0, 0.85);
		float contact_ao = (1.0 - smoothstep(0.0, 0.36, h_above)) * wall_fac * 0.38;
		vec3 dirt_tint = mix(grime_color * 0.86, grime_color * 1.15, n_splash);
		base = mix(base, dirt_tint, dirt_mask * 0.68);
		base *= (1.0 - contact_ao * 0.36);
		ao_out *= clamp(1.0 - dirt_mask * 0.28 - contact_ao * 0.45, 0.35, 1.0);
		rough_out = mix(rough_out, 0.92, dirt_mask * 0.78);
		metal_out *= (1.0 - dirt_mask * 0.65);
		spec_out = mix(spec_out, 0.14, dirt_mask);
	}

	// ---- Painted hangar metal wear / oxidized streaks ----------------------
	if (metal_wear_strength > 0.01) {
		float w_n = value_noise(vec2((v_world.x + v_world.z) * 0.26, v_world.y * 0.42) + vec2(4.1, 9.7));
		float w_fine = value_noise(vec2((v_world.x - v_world.z) * 1.35, v_world.y * 1.05));
		float wear_m = smoothstep(0.56, 0.84, w_n * 0.68 + w_fine * 0.32) * metal_wear_strength;
		vec3 rust_tint = vec3(0.30, 0.24, 0.20);
		base = mix(base, rust_tint, wear_m * 0.52);
		rough_out = mix(rough_out, 0.78, wear_m * 0.80);
		metal_out = mix(metal_out, 0.18, wear_m * 0.65);
		spec_out = mix(spec_out, 0.28, wear_m * 0.65);
	}

	// ---- Procedural organic rain puddles on flat Apron/Taxiway/Concrete ------
	// Soft multi-octave FBM basins + wide damp concrete halo eliminate harsh
	// sticker-like blue edges (screenshot 9370).
	float puddle_mask = 0.0;
	if ((puddle_strength > 0.01 || rain_wetness > 0.01) && wn.y > 0.90) {
		float flat_p = smoothstep(0.90, 0.97, wn.y);
		// Keep Runway 08/26 center strip dry on clear days so markings & skid marks stay crisp.
		float rwy_z = -675.0 - v_world.x * 0.01396;
		float in_rwy = (1.0 - smoothstep(26.0, 38.0, abs(v_world.z - rwy_z)))
				* (1.0 - smoothstep(1060.0, 1095.0, abs(v_world.x)));
		float dry_gate = mix(1.0, 0.10, in_rwy * (1.0 - rain_wetness));

		float p_lo = mix(0.76, 0.52, clamp(puddle_strength + rain_wetness * 0.45, 0.0, 1.0));
		vec2 warp = vec2(
				value_noise(v_world.xz * 0.13 + vec2(4.2, -8.1)),
				value_noise(v_world.xz * 0.13 + vec2(-11.6, 5.7))) - 0.5;
		float p_n = fbm3(v_world.xz * 0.055 + warp * 1.15 + vec2(3.1, 7.7)) * 0.72
				+ fbm3(v_world.xz * 0.22 + vec2(11.4, -5.2)) * 0.20
				+ macro_a * 0.08;
		float p_raw = smoothstep(p_lo - 0.06, p_lo + 0.16, p_n) * flat_p * dry_gate;
		// Wide capillary damp concrete rim + gradual feathered standing water core.
		float damp_rim = smoothstep(0.02, 0.56, p_raw);
		puddle_mask = smoothstep(0.40, 0.92, p_raw);

		// Global rain sheen darkens damp concrete/asphalt naturally (no cartoon blue cutout).
		float damp_all = clamp(max(damp_rim * 0.90, rain_wetness * 0.70 * flat_p), 0.0, 1.0);
		base *= mix(1.0, 0.72, damp_all);
		base = mix(base, base * vec3(0.48, 0.50, 0.53), puddle_mask);
		rough_out = mix(rough_out, 0.46, damp_all * 0.68);
		rough_out = mix(rough_out, max(puddle_roughness, 0.135), puddle_mask);
		spec_out = mix(spec_out, 0.34, damp_all * 0.48);
		spec_out = mix(spec_out, 0.54, puddle_mask);
		nrm_depth *= (1.0 - puddle_mask * 0.86);

		if (puddle_mask > 0.02) {
			float ripple_fade = 1.0 - smoothstep(25.0, 115.0, view_dist);
			vec2 rip = vec2(
					sin(v_world.x * 2.4 + TIME * 1.45),
					cos(v_world.z * 2.1 - TIME * 1.15)) * (0.015 * ripple_fade * puddle_mask);
			n_off.x += rip.x;
			n_off.z += rip.y;
		}
	}

	// ---- Distant steppe horizon aerial perspective melt --------------------
	if (horizon_haze_strength > 0.01) {
		float h_fade = smoothstep(haze_start, haze_end, view_dist) * horizon_haze_strength;
		base = mix(base, horizon_haze_color, h_fade);
		rough_out = mix(rough_out, 0.96, h_fade * 0.5);
	}

	// Safe world-space normal perturbation converted to view space (Metal safe).
	vec3 world_n = normalize(wn + n_off * nrm_depth);
	if (dot(world_n, wn) < 0.15) {
		world_n = wn;
	}
	if (puddle_mask > 0.02) {
		vec3 flat_n = normalize(vec3(n_off.x * 0.35, 1.0, n_off.z * 0.35));
		world_n = normalize(mix(world_n, flat_n, puddle_mask * 0.92));
	}

	ALBEDO = base;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	ROUGHNESS = clamp(rough_out, 0.04, 0.98);
	METALLIC = clamp(metal_out, 0.0, 0.95);
	SPECULAR = clamp(spec_out, 0.05, 0.95);
	AO = clamp(ao_out, 0.25, 1.0);
	AO_LIGHT_AFFECT = 0.55;
}
