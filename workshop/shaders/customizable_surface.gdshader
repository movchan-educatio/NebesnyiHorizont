shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Drone Workshop Unified Opaque PBR Surface Shader (Forward+ & Mobile compatible).
// Guarantees accurate sRGB -> linear color response (no dirty multiply or double gamma),
// clean white & detailed black preservation, object-space triplanar detail maps (works
// even on 0-UV meshes), neutral luminance detail preservation from authored textures,
// and all 13 opaque PBR coatings via uniform parameters (zero shader recompilation).

uniform vec3 base_color : source_color = vec3(0.96, 0.97, 0.97);
uniform vec3 secondary_color : source_color = vec3(0.0, 0.898, 1.0);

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

// Normalized local metric scale so weave/grain density matches across 3" to 2.8m drones
uniform vec3 mesh_metric_scale = vec3(4.5, 4.5, 4.5);
// 0 = LOW (1-tap projection, fast mobile), 1 = MEDIUM, 2 = HIGH
uniform int quality_tier : hint_range(0, 2) = 1;

// Original authored GLB texture preservation (neutral luminance only -> zero hue bleed!)
uniform sampler2D source_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_albedo : hint_range(0.0, 1.0) = 0.0;
uniform float source_mean_luma : hint_range(0.02, 1.0) = 0.5;
uniform float source_detail_strength : hint_range(0.0, 1.0) = 0.24;

uniform sampler2D source_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_normal : hint_range(0.0, 1.0) = 0.0;
uniform float source_normal_strength : hint_range(0.0, 1.5) = 0.75;

uniform sampler2D source_roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float has_source_roughness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying vec3 v_view_axis_x;
varying vec3 v_view_axis_y;
varying vec3 v_view_axis_z;

void vertex() {
	v_local_pos = VERTEX * mesh_metric_scale;
	v_local_nrm = normalize(NORMAL);
	v_view_axis_x = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_view_axis_y = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_view_axis_z = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec3 p = v_local_pos * detail_scale;
	vec3 an = abs(normalize(v_local_nrm));
	vec3 w = pow(an + vec3(0.0001), vec3(4.0));
	w /= (w.x + w.y + w.z);

	vec4 d_mask;
	vec3 obj_n_delta = vec3(0.0);

	if (quality_tier == 0) {
		// LOWSPEC fast single dominant-axis projection (1 mask tap + 1 normal tap)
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
		// MEDIUM / HIGH seamless 3-axis triplanar projection (distortion-free on any UV/0-UV mesh)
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

	// Combine authored GLB normal map (when present & valid tangent) with triplanar detail normal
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

	// 1. Base calibrated linear albedo
	vec3 col = base_color;
	if (vent_darken > 0.01) {
		// Preserves crisp dark machined motor vent accents without flat single-color blobs
		col = mix(col, col * 0.24 + vec3(0.014, 0.016, 0.019), vent_darken);
	}

	// 2. Pearlescent view-angle Fresnel shift
	if (pearl_strength > 0.01) {
		float p_fresnel = quality_tier == 0 ? pow(1.0 - ndv, 2.2) : smoothstep(0.08, 0.88, pow(1.0 - ndv, 1.85));
		vec3 pearl_mix = mix(col, secondary_color, clamp(p_fresnel * pearl_strength, 0.0, 0.92));
		// Keep a clean iridescent mid-band luminance boost so pearl feels luminous, not muddy
		float mid_band = sin(p_fresnel * 3.14159) * 0.10 * pearl_strength;
		col = pearl_mix + (col + secondary_color) * mid_band;
	}

	// 3. Neutralized detail modulation from authored GLB albedo texture (ZERO color bleed!)
	if (has_source_albedo > 0.5 && source_detail_strength > 0.005) {
		vec3 src_rgb = texture(source_albedo_tex, UV).rgb;
		float src_luma = dot(src_rgb, vec3(0.2126, 0.7152, 0.0722));
		float rel_detail = clamp(src_luma / max(source_mean_luma, 0.04), 0.78, 1.14);
		float base_luma = dot(base_color, vec3(0.2126, 0.7152, 0.0722));
		// Protect pure whites from getting muddied by dark authored textures
		float white_guard = mix(1.0, 0.22, smoothstep(0.45, 0.88, base_luma));
		col *= mix(1.0, rel_detail, source_detail_strength * white_guard);
	}

	// 4. Material surface microstructure (Carbon 2x2 weave / Forged Carbon / Brushed / Fabric / TPU)
	float h_delta = (d_mask.r - 0.5) * 2.0; // -1..+1
	float mod_factor = clamp(1.0 + h_delta * detail_albedo_contrast, 0.42, 1.48);
	col *= mod_factor;

	// Directional carbon/forged/brushed fiber sheen so dark black carbon shows unmistakable 3D weave
	if (weave_aniso_sheen > 0.01) {
		float view_az = atan(v_dir.x, max(abs(v_dir.z), 0.001));
		float dir_phase = cos((d_mask.a * 3.14159) + view_az * 1.35);
		float sheen = (0.5 + 0.5 * dir_phase) * weave_aniso_sheen;
		// Subtle additive lift for dark carbon tows + multiplicative modulation for colored carbon
		float dark_weight = 1.0 - smoothstep(0.02, 0.35, dot(base_color, vec3(0.2126, 0.7152, 0.0722)));
		col *= mix(0.88, 1.14, sheen);
		col += mix(base_color * 0.16 + vec3(0.012, 0.0135, 0.016), base_color * 0.09, 1.0 - dark_weight) * sheen * d_mask.r;
	}

	// Automotive metallic micro-flakes (full sparkle on Medium/High, smooth on Low)
	float flake_glint = 0.0;
	if (flake_strength > 0.01 && quality_tier >= 1) {
		float f_mask = d_mask.a;
		float glint_angle = pow(max(dot(n_view, normalize(v_dir + vec3(0.25, 0.65, 0.45))), 0.0), 10.0);
		flake_glint = f_mask * flake_strength * (0.30 + 0.70 * glint_angle);
		col += mix(col, vec3(1.0), 0.45) * (flake_glint * 0.24);
	}

	// Subtle micro-AO from weave gaps / rubber pores
	float ao_val = mix(1.0, clamp(d_mask.b, 0.35, 1.0), detail_ao_strength);

	// 5. Roughness & Metallic assembly
	float rough = roughness_val + (d_mask.g - 0.5) * 2.0 * detail_roughness_var;
	if (has_source_roughness > 0.5 && quality_tier >= 1) {
		float src_r = texture(source_roughness_tex, UV).g;
		rough = mix(rough, clamp(rough + (src_r - 0.5) * 0.25, 0.04, 0.98), 0.35);
	}
	rough = clamp(rough - flake_glint * 0.14, 0.04, 0.98);

	float met = clamp(metallic_val + flake_glint * 0.18, 0.0, 1.0);
	float cc = clamp(clearcoat_val * (quality_tier == 0 ? 0.55 : 1.0), 0.0, 1.0);

	// Subtle dark-color edge relief so Carbon Black / Night Black never flattens into a silhouette
	float lum_out = dot(col, vec3(0.2126, 0.7152, 0.0722));
	if (lum_out < 0.035 && metallic_val < 0.5) {
		col += vec3(0.008, 0.009, 0.011) * fresnel * (1.0 - roughness_val * 0.55);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	METALLIC = met;
	ROUGHNESS = rough;
	SPECULAR = specular_val;
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.45;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = clearcoat_rough_val;
	EMISSION = vec3(0.0);
}
