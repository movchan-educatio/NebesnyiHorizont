shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Drone Workshop Unified Opaque PBR Surface Shader (Forward+ & Mobile compatible).
// Layer pipeline (Section 10 of DRONE_WORKSHOP_PLAN.md):
//   1. Base material (Factory GLB or calibrated linear PBR paint)
//   2. Primary & Secondary zone color + pearlescent view shift
//   3. Livery / Camouflage / Pattern in seamless normalized Drone Space
//   4. Surface microstructure (3K Carbon / Forged Carbon / Brushed / Fabric / TPU / Flakes)
//   5. Baked pre-composited 6-face Sticker Atlas (O(1) single pass, depth-gated, zero Z-fighting)
//   6. Live interactive preview sticker slot (Workshop editor only; disabled in flight)
//   7. Final PBR coating properties + vinyl finishes (Matte / Gloss / Metallic / Reflective)

#include "res://workshop/shaders/collection_finish.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.96, 0.97, 0.97);
uniform vec3 secondary_color : source_color = vec3(0.0, 0.898, 1.0);
uniform float use_factory_albedo : hint_range(0.0, 1.0) = 0.0;

uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_val : hint_range(0.04, 1.0) = 0.42;
uniform float specular_val : hint_range(0.0, 1.0) = 0.50;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.15;
uniform float clearcoat_rough_val : hint_range(0.02, 1.0) = 0.20;

// Neutral detail & normal maps from WorkshopTextureLibrary
uniform sampler2D detail_mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale : hint_range(0.5, 64.0) = 12.0;
uniform float detail_normal_strength : hint_range(0.0, 2.0) = 0.20;
uniform float detail_albedo_contrast : hint_range(0.0, 1.0) = 0.06;
uniform float detail_roughness_var : hint_range(0.0, 0.6) = 0.08;
uniform float detail_ao_strength : hint_range(0.0, 1.0) = 0.15;

// Coating-specific physical responses
uniform float weave_aniso_sheen : hint_range(0.0, 1.0) = 0.0;
uniform float flake_strength : hint_range(0.0, 1.0) = 0.0;
uniform float pearl_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vent_darken : hint_range(0.0, 1.0) = 0.0;

// Normalized local metric scale + Unified Drone-Space transform (for seamless liveries & stickers)
uniform vec3 mesh_metric_scale = vec3(4.5, 4.5, 4.5);
uniform mat4 drone_space_xf = mat4(1.0);
uniform int quality_tier : hint_range(0, 2) = 1;

// Original authored GLB texture preservation
uniform sampler2D source_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_albedo : hint_range(0.0, 1.0) = 0.0;
uniform float source_mean_luma : hint_range(0.02, 1.0) = 0.5;
uniform float source_detail_strength : hint_range(0.0, 1.0) = 0.24;

uniform sampler2D source_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_normal : hint_range(0.0, 1.0) = 0.0;
uniform float source_normal_strength : hint_range(0.0, 1.5) = 0.75;

uniform sampler2D source_roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_roughness : hint_range(0.0, 1.0) = 0.0;

// Stage 4: Livery / Pattern layer (single cached weight mask -> instant color/transform updates)
uniform float has_livery : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D livery_mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 livery_primary : source_color = vec3(0.96, 0.97, 0.97);
uniform vec3 livery_secondary : source_color = vec3(0.09, 0.10, 0.11);
uniform vec3 livery_accent : source_color = vec3(1.0, 0.40, 0.11);
uniform float livery_scale : hint_range(0.25, 4.0) = 1.0;
uniform vec2 livery_rot_cs = vec2(1.0, 0.0); // (cos(rad), sin(rad))
uniform vec2 livery_offset = vec2(0.0, 0.0);
uniform float livery_intensity : hint_range(0.0, 1.0) = 0.92;
uniform float livery_symmetry : hint_range(0.0, 1.0) = 1.0;

// Stage 4: Pre-composited 6-face Sticker Atlas (O(1) in flight for unlimited stickers!)
uniform float has_stickers : hint_range(0.0, 1.0) = 0.0;
uniform float sticker_eligible : hint_range(0.0, 1.0) = 1.0;
uniform sampler2DArray sticker_albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray sticker_props_arr : filter_nearest, repeat_disable;

// Stage 4: Live interactive sticker preview slot (active only while dragging in Workshop)
uniform float live_sticker_active : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D live_sticker_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int live_sticker_face = 0;
uniform vec4 live_sticker_uv_params = vec4(0.0, 0.0, 0.22, 1.0); // (pos_u, pos_v, scale, aspect_w_over_h)
uniform vec4 live_sticker_rot_flip = vec4(1.0, 0.0, 1.0, 1.0);  // (cos, sin, flip_h_sign, flip_v_sign)
uniform vec3 live_sticker_depth_params = vec3(0.56, 0.24, 0.0); // (depth, depth_tol, symmetry)
uniform vec3 live_sticker_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec4 live_sticker_style = vec4(0.0, 1.0, 0.33, 0.0);    // (use_tint, opacity, finish_code, is_text)

// Stage 8: Wear, Dirt, Scratches & Flight Grime (Layer 6 — zero texture cost when inactive)
uniform sampler2D wear_mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wear_params = vec4(0.0, 0.0, 0.0, 0.0); // (edge_wear, dirt, scratch, flight_grime)
uniform vec3 wear_zone_mult = vec3(1.0, 1.0, 1.0);   // (edge_mult, dirt_mult, scratch_mult)
uniform vec3 wear_dirt_color : source_color = vec3(0.455, 0.384, 0.306);

varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying vec3 v_drone_pos;
varying vec3 v_drone_nrm;
varying vec3 v_view_axis_x;
varying vec3 v_view_axis_y;
varying vec3 v_view_axis_z;

void vertex() {
	v_local_pos = VERTEX * mesh_metric_scale;
	v_local_nrm = normalize(NORMAL);
	v_drone_pos = (drone_space_xf * vec4(VERTEX, 1.0)).xyz;
	v_drone_nrm = normalize(transpose(inverse(mat3(drone_space_xf))) * NORMAL);
	v_view_axis_x = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_view_axis_y = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_view_axis_z = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec2 transform_livery_uv(vec2 raw_uv) {
	vec2 p = raw_uv;
	if (livery_symmetry > 0.5) {
		p.x = abs(p.x);
	}
	vec2 r = vec2(
		p.x * livery_rot_cs.x - p.y * livery_rot_cs.y,
		p.x * livery_rot_cs.y + p.y * livery_rot_cs.x
	);
	return r * livery_scale + livery_offset + vec2(0.5);
}

vec4 eval_live_sticker_sample(vec2 frag_uv, float frag_depth, vec2 pos_uv, float scale_v, float aspect,
		vec2 rot_cs, vec2 flip_signs, float anchor_depth, float depth_tol) {
	float d_diff = abs(frag_depth - anchor_depth);
	float d_ok = 1.0 - smoothstep(depth_tol * 0.65, depth_tol, d_diff);
	if (d_ok < 0.01) {
		return vec4(0.0);
	}
	vec2 d = frag_uv - pos_uv;
	// Inverse rotate
	vec2 rd = vec2(
		d.x * rot_cs.x + d.y * rot_cs.y,
		-d.x * rot_cs.y + d.y * rot_cs.x
	);
	float half_w = max(scale_v * aspect * 0.5, 0.005);
	float half_h = max(scale_v * 0.5, 0.005);
	vec2 local_st = vec2(rd.x / (half_w * 2.0), rd.y / (half_h * 2.0));
	local_st *= flip_signs;
	vec2 tex_uv = local_st + vec2(0.5);
	if (tex_uv.x < 0.002 || tex_uv.x > 0.998 || tex_uv.y < 0.002 || tex_uv.y > 0.998) {
		return vec4(0.0);
	}
	vec4 s = texture(live_sticker_tex, tex_uv);
	vec3 rgb = mix(s.rgb, s.rgb * live_sticker_color, live_sticker_style.x);
	return vec4(rgb, s.a * live_sticker_style.y * d_ok);
}

void apply_vinyl_layer(inout vec3 col, inout float rough, inout float met, inout float cc,
		inout vec3 emiss, vec3 s_rgb, float s_alpha, float finish_code, float ndv) {
	if (s_alpha < 0.004) {
		return;
	}
	float a = clamp(s_alpha, 0.0, 1.0);
	float v_rough = 0.15;
	float v_met = 0.0;
	float v_cc = 0.86;
	float v_retro = 0.0;
	if (finish_code < 0.17) {
		// Matte Vinyl
		v_rough = 0.74;
		v_met = 0.0;
		v_cc = 0.02;
	} else if (finish_code < 0.50) {
		// Gloss Vinyl
		v_rough = 0.15;
		v_met = 0.0;
		v_cc = 0.88;
	} else if (finish_code < 0.83) {
		// Metallic Vinyl
		v_rough = 0.24;
		v_met = 0.86;
		v_cc = 0.44;
	} else {
		// Reflective Vinyl (micro-prismatic retro-reflection)
		v_rough = 0.16;
		v_met = 0.36;
		v_cc = 0.78;
		v_retro = 1.0;
	}

	vec3 vinyl_col = s_rgb;
	if (v_retro > 0.5) {
		float retro_beam = pow(ndv, 2.2);
		vinyl_col = clamp(vinyl_col * (1.0 + retro_beam * 0.42), vec3(0.0), vec3(1.0));
		emiss += vinyl_col * (pow(ndv, 3.6) * 0.22 * a);
	}

	col = mix(col, vinyl_col, a);
	rough = mix(rough, v_rough, a);
	met = mix(met, v_met, a);
	cc = mix(cc, v_cc, a);
}

void fragment() {
	vec3 p = v_local_pos * detail_scale;
	vec3 an = abs(normalize(v_local_nrm));
	vec3 w = pow(an + vec3(0.0001), vec3(4.0));
	w /= (w.x + w.y + w.z);

	vec4 d_mask;
	vec3 obj_n_delta = vec3(0.0);

	if (quality_tier == 0) {
		vec2 dom_uv;
		int axis = 1;
		if (an.x >= an.y && an.x >= an.z) {
			dom_uv = p.zy;
			axis = 0;
		} else if (an.y >= an.z) {
			dom_uv = p.xz;
			axis = 1;
		} else {
			dom_uv = p.xy;
			axis = 2;
		}
		d_mask = texture(detail_mask_tex, dom_uv);
		if (detail_normal_strength > 0.01) {
			vec2 dn = texture(detail_normal_tex, dom_uv).xy * 2.0 - 1.0;
			if (axis == 0) {
				obj_n_delta = vec3(0.0, dn.y, dn.x);
			} else if (axis == 1) {
				obj_n_delta = vec3(dn.x, 0.0, dn.y);
			} else {
				obj_n_delta = vec3(dn.x, dn.y, 0.0);
			}
		}
	} else {
		vec4 mx = texture(detail_mask_tex, p.zy);
		vec4 my = texture(detail_mask_tex, p.xz);
		vec4 mz = texture(detail_mask_tex, p.xy);
		d_mask = mx * w.x + my * w.y + mz * w.z;

		if (detail_normal_strength > 0.01) {
			vec2 dnx = texture(detail_normal_tex, p.zy).xy * 2.0 - 1.0;
			vec2 dny = texture(detail_normal_tex, p.xz).xy * 2.0 - 1.0;
			vec2 dnz = texture(detail_normal_tex, p.xy).xy * 2.0 - 1.0;
			obj_n_delta = vec3(0.0, dnx.y, dnx.x) * w.x
				+ vec3(dny.x, 0.0, dny.y) * w.y
				+ vec3(dnz.x, dnz.y, 0.0) * w.z;
		}
	}

	vec3 n_view = normalize(NORMAL);
	if (has_source_normal > 0.5 && quality_tier >= 1) {
		float t_len = dot(TANGENT, TANGENT);
		float b_len = dot(BINORMAL, BINORMAL);
		if (t_len > 0.01 && b_len > 0.01) {
			vec2 sn = texture(source_normal_tex, UV).xy * 2.0 - 1.0;
			n_view = normalize(n_view + (TANGENT * sn.x + BINORMAL * sn.y) * source_normal_strength);
		}
	}
	if (detail_normal_strength > 0.01) {
		float ns = detail_normal_strength * (quality_tier == 0 ? 0.72 : 1.0);
		vec3 view_delta = (v_view_axis_x * obj_n_delta.x + v_view_axis_y * obj_n_delta.y + v_view_axis_z * obj_n_delta.z) * ns;
		n_view = normalize(n_view + view_delta);
	}
	NORMAL = n_view;

	vec3 v_dir = normalize(VIEW);
	float ndv = clamp(abs(dot(n_view, v_dir)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2);

	// 1. Base calibrated linear albedo (or untouched factory GLB albedo for uncustomized zones)
	vec3 col = base_color;
	if (use_factory_albedo > 0.5) {
		if (has_source_albedo > 0.5) {
			col = texture(source_albedo_tex, UV).rgb * base_color;
		}
	} else {
		if (vent_darken > 0.01) {
			col = mix(col, col * 0.24 + vec3(0.014, 0.016, 0.019), vent_darken);
		}

		// 2. Pearlescent view-angle Fresnel shift
		if (pearl_strength > 0.01) {
			float p_fresnel = quality_tier == 0 ? pow(1.0 - ndv, 2.2) : smoothstep(0.08, 0.88, pow(1.0 - ndv, 1.85));
			vec3 pearl_mix = mix(col, secondary_color, clamp(p_fresnel * pearl_strength, 0.0, 0.92));
			float mid_band = sin(p_fresnel * 3.14159) * 0.10 * pearl_strength;
			col = pearl_mix + (col + secondary_color) * mid_band;
		}

		// 3. Neutralized detail modulation from authored GLB albedo texture (ZERO color bleed!)
		if (has_source_albedo > 0.5 && source_detail_strength > 0.005) {
			vec3 src_rgb = texture(source_albedo_tex, UV).rgb;
			float src_luma = dot(src_rgb, vec3(0.2126, 0.7152, 0.0722));
			float rel_detail = clamp(src_luma / max(source_mean_luma, 0.04), 0.78, 1.14);
			float base_luma = dot(base_color, vec3(0.2126, 0.7152, 0.0722));
			float white_guard = mix(1.0, 0.22, smoothstep(0.45, 0.88, base_luma));
			col *= mix(1.0, rel_detail, source_detail_strength * white_guard);
		}
	}

	// 4. Stage 4 LIVERY / CAMOUFLAGE / PATTERN layer in unified Drone Space
	if (has_livery > 0.5 && livery_intensity > 0.005) {
		vec3 adn_l = abs(normalize(v_drone_nrm));
		vec4 l_mask;
		if (quality_tier == 0) {
			// Single dominant-axis projection on LOWSPEC mobile
			vec2 luv_raw = adn_l.y >= max(adn_l.x, adn_l.z) ? v_drone_pos.xz : (adn_l.x >= adn_l.z ? vec2(v_drone_pos.z, -v_drone_pos.y) : vec2(v_drone_pos.x, -v_drone_pos.y));
			l_mask = texture(livery_mask_tex, transform_livery_uv(luv_raw));
		} else {
			// Smooth triplanar drone-space blend -> zero vertical wall stretching!
			vec3 lw = pow(adn_l + vec3(0.0001), vec3(4.0));
			lw /= (lw.x + lw.y + lw.z);
			vec4 l_top = texture(livery_mask_tex, transform_livery_uv(v_drone_pos.xz));
			vec4 l_side_x = texture(livery_mask_tex, transform_livery_uv(vec2(v_drone_pos.z, -v_drone_pos.y)));
			vec4 l_side_z = texture(livery_mask_tex, transform_livery_uv(vec2(v_drone_pos.x, -v_drone_pos.y)));
			l_mask = l_top * lw.y + l_side_x * lw.x + l_side_z * lw.z;
		}
		// Channel convention:
		//   B = primary livery fill weight (1.0 for full-cover camos, 0.0 for transparent overlays)
		//   R = secondary color weight
		//   G = accent color weight
		//   A = overall pattern coverage
		vec3 liv_col = mix(col, livery_primary, clamp(l_mask.b, 0.0, 1.0));
		liv_col = mix(liv_col, livery_secondary, clamp(l_mask.r, 0.0, 1.0));
		liv_col = mix(liv_col, livery_accent, clamp(l_mask.g, 0.0, 1.0));
		float liv_cov = clamp(l_mask.a * livery_intensity, 0.0, 1.0);
		col = mix(col, liv_col, liv_cov);
	}

	// 5. Material surface microstructure (Carbon 2x2 weave / Forged Carbon / Brushed / Fabric / TPU)
	if (use_factory_albedo < 0.5) {
		float h_delta = (d_mask.r - 0.5) * 2.0;
		float mod_factor = clamp(1.0 + h_delta * detail_albedo_contrast, 0.42, 1.48);
		col *= mod_factor;

		if (weave_aniso_sheen > 0.01) {
			float view_az = atan(v_dir.x, max(abs(v_dir.z), 0.001));
			float dir_phase = cos((d_mask.a * 3.14159) + view_az * 1.35);
			float sheen = (0.5 + 0.5 * dir_phase) * weave_aniso_sheen;
			float dark_weight = 1.0 - smoothstep(0.02, 0.35, dot(col, vec3(0.2126, 0.7152, 0.0722)));
			col *= mix(0.88, 1.14, sheen);
			col += mix(col * 0.16 + vec3(0.012, 0.0135, 0.016), col * 0.09, 1.0 - dark_weight) * sheen * d_mask.r;
		}
	}

	float flake_glint = 0.0;
	if (use_factory_albedo < 0.5 && flake_strength > 0.01 && quality_tier >= 1) {
		float f_mask = d_mask.a;
		float glint_angle = pow(max(dot(n_view, normalize(v_dir + vec3(0.25, 0.65, 0.45))), 0.0), 10.0);
		flake_glint = f_mask * flake_strength * (0.30 + 0.70 * glint_angle);
		col += mix(col, vec3(1.0), 0.45) * (flake_glint * 0.24);
	}

	float ao_val = use_factory_albedo < 0.5 ? mix(1.0, clamp(d_mask.b, 0.35, 1.0), detail_ao_strength) : 1.0;

	float rough = roughness_val;
	if (use_factory_albedo < 0.5) {
		rough += (d_mask.g - 0.5) * 2.0 * detail_roughness_var;
	}
	if (has_source_roughness > 0.5 && quality_tier >= 1) {
		float src_r = dot(texture(source_roughness_tex, UV),source_rough_channel);
		rough = use_factory_albedo > 0.5 ? clamp(src_r * roughness_val, 0.04, 0.98)
			: mix(rough, clamp(rough + (src_r - 0.5) * 0.25, 0.04, 0.98), 0.35);
	}
	rough = clamp(rough - flake_glint * 0.14, 0.04, 0.98);

	float met = clamp(metallic_val + flake_glint * 0.18, 0.0, 1.0);
	float cc = clamp(clearcoat_val * (quality_tier == 0 ? 0.55 : 1.0), 0.0, 1.0);
	vec3 emiss = vec3(0.0);
	if (dot(source_ao_channel,vec4(1.0)) > 0.0) {
		ao_val *= mix(0.22,1.0,dot(texture(source_ao_tex,UV),source_ao_channel));
	}
	if (finish_id > 0 && finish_zone > 0) {
		vec3 local = (v_local_pos/mesh_metric_scale-part_center)/part_extent;
		vec3 eye = vec3(dot(v_dir,v_view_axis_x),dot(v_dir,v_view_axis_y),dot(v_dir,v_view_axis_z));
		// Fittings have their own UVs. The GLB normal map describes only the original surface.
		if (UV2.x < -40.5 && UV2.x > -46.5) { n_view = normalize(v_view_axis_x*v_local_nrm.x + v_view_axis_y*v_local_nrm.y + v_view_axis_z*v_local_nrm.z); }
		apply_finish(local,an,v_drone_pos,normalize(v_drone_nrm),fresnel,eye,quality_tier,UV,UV2.x,col,rough,met,cc,emiss,n_view);
		NORMAL = n_view;
	}

	// 6. Stage 4 STICKERS (Pre-composited O(1) 6-face Atlas + Live Workshop Preview Slot)
	if (sticker_eligible > 0.5 && (has_stickers > 0.5 || live_sticker_active > 0.5)) {
		vec3 dn = normalize(v_drone_nrm);
		vec3 adn = abs(dn);
		int face_id = 0;
		vec2 face_uv = vec2(0.0);
		float frag_depth = 0.5;
		float face_facing = 0.0;

		if (adn.y >= adn.x && adn.y >= adn.z) {
			face_facing = adn.y;
			if (dn.y >= 0.0) {
				face_id = 0;
				face_uv = vec2(-v_drone_pos.x, -v_drone_pos.z);
				frag_depth = clamp(v_drone_pos.y + 0.5, 0.0, 1.0);
			} else {
				face_id = 1;
				face_uv = vec2(-v_drone_pos.x, v_drone_pos.z);
				frag_depth = clamp(-v_drone_pos.y + 0.5, 0.0, 1.0);
			}
		} else if (adn.z >= adn.x) {
			face_facing = adn.z;
			if (dn.z <= 0.0) {
				face_id = 2;
				face_uv = vec2(-v_drone_pos.x, -v_drone_pos.y);
				frag_depth = clamp(-v_drone_pos.z + 0.5, 0.0, 1.0);
			} else {
				face_id = 3;
				face_uv = vec2(v_drone_pos.x, -v_drone_pos.y);
				frag_depth = clamp(v_drone_pos.z + 0.5, 0.0, 1.0);
			}
		} else {
			face_facing = adn.x;
			if (dn.x <= 0.0) {
				face_id = 4;
				face_uv = vec2(-v_drone_pos.z, -v_drone_pos.y);
				frag_depth = clamp(-v_drone_pos.x + 0.5, 0.0, 1.0);
			} else {
				face_id = 5;
				face_uv = vec2(v_drone_pos.z, -v_drone_pos.y);
				frag_depth = clamp(v_drone_pos.x + 0.5, 0.0, 1.0);
			}
		}

		float angle_fade = smoothstep(0.34, 0.54, face_facing);
		if (angle_fade > 0.01) {
			vec2 atlas_uv = face_uv + vec2(0.5);
			// 6a. Baked O(1) Atlas
			if (has_stickers > 0.5 && atlas_uv.x >= 0.001 && atlas_uv.x <= 0.999 && atlas_uv.y >= 0.001 && atlas_uv.y <= 0.999) {
				vec3 arr_coord = vec3(atlas_uv, float(face_id));
				vec4 s_alb = texture(sticker_albedo_arr, arr_coord);
				if (s_alb.a > 0.008) {
					vec4 s_props = texture(sticker_props_arr, arr_coord);
					float d_tol = max(s_props.b, 0.06);
					float d_diff = abs(frag_depth - s_props.g);
					float d_ok = 1.0 - smoothstep(d_tol * 0.65, d_tol, d_diff);
					float s_alpha = s_alb.a * angle_fade * d_ok;
					apply_vinyl_layer(col, rough, met, cc, emiss, s_alb.rgb, s_alpha, s_props.r, ndv);
				}
			}

			// 6b. Live Workshop Interactive Preview Slot (zero lag during slider drag!)
			if (live_sticker_active > 0.5) {
				vec4 live_s = vec4(0.0);
				if (face_id == live_sticker_face) {
					live_s = eval_live_sticker_sample(
						face_uv, frag_depth,
						live_sticker_uv_params.xy, live_sticker_uv_params.z, live_sticker_uv_params.w,
						live_sticker_rot_flip.xy, live_sticker_rot_flip.zw,
						live_sticker_depth_params.x, live_sticker_depth_params.y
					);
				}
				if (live_sticker_depth_params.z > 0.5) {
					int m_face = live_sticker_face == 4 ? 5 : (live_sticker_face == 5 ? 4 : live_sticker_face);
					if (face_id == m_face && (m_face != live_sticker_face || abs(live_sticker_uv_params.x) > 0.012)) {
						vec2 m_pos = vec2(-live_sticker_uv_params.x, live_sticker_uv_params.y);
						vec2 m_rot = vec2(live_sticker_rot_flip.x, -live_sticker_rot_flip.y);
						vec2 m_flip = vec2(
							live_sticker_style.w > 0.5 ? live_sticker_rot_flip.z : -live_sticker_rot_flip.z,
							live_sticker_rot_flip.w
						);
						vec4 mir_s = eval_live_sticker_sample(
							face_uv, frag_depth,
							m_pos, live_sticker_uv_params.z, live_sticker_uv_params.w,
							m_rot, m_flip,
							live_sticker_depth_params.x, live_sticker_depth_params.y
						);
						if (mir_s.a > live_s.a) {
							live_s = mir_s;
						}
					}
				}
				if (live_s.a > 0.005) {
					apply_vinyl_layer(col, rough, met, cc, emiss, live_s.rgb, live_s.a * angle_fade, live_sticker_style.z, ndv);
				}
			}
		}
	}

	// 7. Stage 8 WEAR, DIRT, SCRATCHES & FLIGHT GRIME (Layer 6 — natural edge wear, prop scuffs, field dust)
	float wear_sum = wear_params.x + wear_params.y + wear_params.z + wear_params.w;
	if (wear_sum > 0.004) {
		vec3 wp = v_drone_pos * 2.8 + vec3(0.5);
		vec3 wadn = abs(normalize(v_drone_nrm));
		vec4 w_mask;
		if (quality_tier == 0) {
			vec2 wuv = wadn.y >= max(wadn.x, wadn.z) ? wp.xz : (wadn.x >= wadn.z ? wp.zy : wp.xy);
			w_mask = texture(wear_mask_tex, wuv);
		} else {
			vec3 ww = pow(wadn + vec3(0.0001), vec3(4.0));
			ww /= (ww.x + ww.y + ww.z);
			w_mask = texture(wear_mask_tex, wp.zy) * ww.x
				+ texture(wear_mask_tex, wp.xz) * ww.y
				+ texture(wear_mask_tex, wp.xy) * ww.z;
		}
		float outer_dist = clamp(length(v_drone_pos.xz) * 1.9, 0.0, 1.0);
		float edge_exposure = clamp(pow(1.0 - ndv, 1.6) * 0.55 + outer_dist * 0.48 + (1.0 - abs(v_drone_nrm.y)) * 0.28, 0.0, 1.0);

		float ew_amt = clamp(wear_params.x * wear_zone_mult.x, 0.0, 1.0);
		float edge_wear_mask = smoothstep(1.0 - ew_amt * 0.88, 1.0 - ew_amt * 0.25, w_mask.g * 0.68 + edge_exposure * 0.52) * ew_amt;
		vec3 worn_sub = mix(vec3(0.08, 0.085, 0.095), vec3(0.36, 0.38, 0.41), clamp(met + 0.28, 0.0, 0.85));
		col = mix(col, worn_sub, edge_wear_mask * 0.58);
		rough = mix(rough, clamp(rough + 0.24, 0.45, 0.94), edge_wear_mask * 0.72);
		cc *= (1.0 - edge_wear_mask * 0.85);

		float scr_amt = clamp(wear_params.z * wear_zone_mult.z, 0.0, 1.0);
		float scr_mask = smoothstep(0.18, 0.78, w_mask.b * (0.65 + edge_exposure * 0.45)) * scr_amt;
		vec3 scr_col = mix(col * 0.55 + vec3(0.24, 0.25, 0.27), vec3(0.58, 0.60, 0.63), clamp(met * 0.75 + 0.22, 0.0, 1.0));
		col = mix(col, scr_col, scr_mask * 0.68);
		rough = mix(rough, 0.58, scr_mask * 0.62);
		cc *= (1.0 - scr_mask * 0.90);

		float total_dirt = clamp((wear_params.y + wear_params.w * 0.85) * wear_zone_mult.y, 0.0, 1.0);
		float belly_bias = smoothstep(0.18, -0.18, v_drone_pos.y) * 0.42;
		float top_dust = smoothstep(0.25, 0.85, v_drone_nrm.y) * 0.30;
		float dirt_field = w_mask.r * 0.72 + w_mask.a * 0.24 + belly_bias + top_dust;
		float dirt_mask = smoothstep(0.95 - total_dirt * 0.86, 1.12 - total_dirt * 0.45, dirt_field) * total_dirt;
		vec3 dust_col = wear_dirt_color * (0.78 + 0.36 * w_mask.a);
		col = mix(col, dust_col, dirt_mask * 0.82);
		rough = mix(rough, 0.92, dirt_mask * 0.88);
		met *= (1.0 - dirt_mask * 0.85);
		cc *= (1.0 - dirt_mask * 0.95);
		ao_val = mix(ao_val, min(ao_val, 0.72), dirt_mask * 0.45);
	}

	// Subtle dark-color edge relief so Carbon Black / Night Black never flattens into a silhouette
	float lum_out = dot(col, vec3(0.2126, 0.7152, 0.0722));
	if (lum_out < 0.035 && met < 0.5) {
		col += vec3(0.008, 0.009, 0.011) * fresnel * (1.0 - rough * 0.55);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	METALLIC = met;
	ROUGHNESS = rough;
	SPECULAR = specular_val;
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.45;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = clearcoat_rough_val;
	EMISSION = emiss;
}
