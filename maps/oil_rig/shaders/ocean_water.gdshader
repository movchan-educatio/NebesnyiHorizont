// ocean_water.gdshader - Deep North Sea mobile ocean for Godot 4 (iOS Metal, 60 FPS).
// - Zero SSR, zero screen-copy, zero depth-texture fetch (TBDR safe).
// - Multi-scale scrolling wave normals + analytic broad North Sea swell.
// - Exact folded-symmetry SDF white foam rings around all 4 main platforms' pilings,
//   corner caissons, and central tanker hull (plus outer_foam_mask for satellites/ships).
// - Physical Schlick Fresnel sky reflections, dual-lobe sun glitter, and seamless horizon.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D wave_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D outer_foam_mask : hint_default_black, filter_linear_mipmap, repeat_disable;

uniform bool use_legacy_foam_mask = false;
uniform float world_size = 2400.0;
uniform float outer_foam_world_size = 2600.0;

uniform vec3 deep_color : source_color = vec3(0.006, 0.022, 0.046);
uniform vec3 shallow_color : source_color = vec3(0.015, 0.056, 0.088);
uniform vec3 foam_color : source_color = vec3(0.88, 0.93, 0.96);
uniform vec3 sky_zenith_color : source_color = vec3(0.14, 0.28, 0.46);
uniform vec3 sky_horizon_color : source_color = vec3(0.50, 0.63, 0.76);
uniform vec3 sun_dir = vec3(-0.72, 0.41, -0.56);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.80);
uniform float wave_speed = 0.030;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec2 rot_uv(vec2 p) {
	return vec2(p.x * 0.766 - p.y * 0.643, p.x * 0.643 + p.y * 0.766);
}

void fragment() {
	float dist = distance(CAMERA_POSITION_WORLD, v_world);
	float chop = 1.0 + rain_wetness * 0.35;

	// Dual-scale rotated scrolling wave normals kill diagonal tile banding across open ocean.
	vec2 uv1 = v_world.xz * 0.011 + vec2(TIME * wave_speed, TIME * wave_speed * 0.48);
	vec2 uv2 = rot_uv(v_world.xz) * 0.024 + vec2(-TIME * wave_speed * 0.68, TIME * wave_speed * 0.39);
	vec3 a = texture(wave_a, uv1).rgb * 2.0 - 1.0;
	vec3 b = texture(wave_b, uv2).rgb * 2.0 - 1.0;

	// Broad 3-wave North Sea swell keeps mid/far ocean rolling naturally without stripe aliasing.
	float ph1 = v_world.x * 0.022 + v_world.z * 0.015 - TIME * 0.85;
	float ph2 = v_world.x * -0.018 + v_world.z * 0.031 - TIME * 1.10;
	float ph3 = v_world.x * 0.009 - v_world.z * 0.024 - TIME * 0.64;
	vec2 swell_g = vec2(
			cos(ph1) * 0.064 - cos(ph2) * 0.044 + cos(ph3) * 0.028,
			cos(ph1) * 0.042 + cos(ph2) * 0.058 - cos(ph3) * 0.042) * chop;
	float swell_h = sin(ph1) * 0.46 + sin(ph2) * 0.34 + sin(ph3) * 0.20;

	float ripple_att = 1.0 - smoothstep(280.0, 2200.0, dist);
	float near_att = 1.0 - smoothstep(95.0, 520.0, dist);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world);
	float view_slope = smoothstep(0.03, 0.28, clamp(V.y, 0.0, 1.0));
	float normal_scale = mix(0.34, 1.0, view_slope);
	vec2 wave_xy = ((a.xy * 0.48 + b.xy * 0.52 * near_att) * (0.30 * chop) + swell_g * 0.58) * ripple_att * normal_scale;
	vec3 wn = normalize(vec3(wave_xy.x, 1.0, wave_xy.y));
	float wn_v = dot(wn, V);
	if (wn_v < 0.08) {
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), clamp((0.08 - wn_v) * 6.5, 0.0, 0.85)));
	}

	// Organic wispy sea-foam turbulence combining wave normals + world-space FBM.
	float lace = clamp((a.x * 0.5 + 0.5) * 0.52 + (b.y * 0.5 + 0.5) * 0.48, 0.0, 1.0);
	float foam_tex_a = clamp(0.5 + (a.y + b.x) * 0.5, 0.0, 1.0);
	float f_turb = vnoise(v_world.xz * 0.14 + vec2(-TIME * 0.22, TIME * 0.14)) * 0.62
			+ vnoise(v_world.xz * 0.36 + vec2(TIME * 0.18, -TIME * 0.26)) * 0.38;

	// ---- Organic breaking sea-spray & trailing wake foam around pilings & Tanker_31 ----
	float foam = 0.0;
	float under_rig_ao = 1.0;
	if (dist < 680.0 && max(abs(v_world.x), abs(v_world.z)) < 360.0) {
		// Domain-warped coordinates break up uniform circular polka-dot halos around legs!
		vec2 drift_dir = vec2(0.82, -0.57);
		vec2 warp_xz = v_world.xz + vec2(f_turb - 0.5, lace - 0.5) * 4.2;
		vec2 q = abs(abs(warp_xz) - vec2(157.5, 157.5));
		float d_rig = 999.0;
		// 4 corner circular caisson drums (r = 11.76 m)
		d_rig = min(d_rig, length(q - vec2(94.08, 94.08)) - 11.76);
		// 16 cylindrical side pilings per platform folded to 4 circles (r = 4.70 m)
		d_rig = min(d_rig, length(q - vec2(80.85, 16.17)) - 4.70);
		d_rig = min(d_rig, length(q - vec2(80.85, 48.51)) - 4.70);
		d_rig = min(d_rig, length(q - vec2(16.17, 80.85)) - 4.70);
		d_rig = min(d_rig, length(q - vec2(48.51, 80.85)) - 4.70);

		// Central Tanker_31 (pos 0,0,0, scale XZ 0.546, yaw +16 deg).
		float ux = 0.96126 * warp_xz.x + 0.27564 * warp_xz.y;
		float uz = -0.27564 * warp_xz.x + 0.96126 * warp_xz.y;
		vec2 tk_p = vec2(ux + 4.15, uz);
		float bow_taper = mix(1.0, 0.55, smoothstep(14.0, 34.0, tk_p.x));
		float d_tk = sd_round_box(vec2(tk_p.x, tk_p.y / max(bow_taper, 0.4)), vec2(30.2, 3.65), 3.2);
		float d_all = min(d_rig, d_tk);

		// Directional drift-wake elongation behind pilings/hull.
		float wake_streak = vnoise(vec2(dot(v_world.xz, drift_dir) * 0.08 - TIME * 0.28,
				dot(v_world.xz, vec2(-drift_dir.y, drift_dir.x)) * 0.28));

		// Ragged churning collar right against steel pilings/hull (never a sharp solid circle!).
		float collar_reach = 1.6 + f_turb * 3.2 + wake_streak * 2.0;
		float inner_collar = (1.0 - smoothstep(-0.3, collar_reach, d_all)) * smoothstep(0.24, 0.72, f_turb * 0.65 + lace * 0.35);

		// Broken wispy foam wisps dissipating irregularly outward (replaces concentric rings).
		float wisp_env = smoothstep(0.5, 2.8, d_all) * (1.0 - smoothstep(3.8, 13.5, d_all));
		float wisp_break = smoothstep(0.42, 0.84, f_turb * 0.52 + wake_streak * 0.32 + foam_tex_a * 0.16);
		float surf_pulse = 0.55 + 0.45 * sin(d_all * 0.75 - TIME * 1.45 + f_turb * 5.2);
		float foam_wisps = wisp_env * wisp_break * surf_pulse;

		foam = max(foam, clamp(inner_collar * 0.86 + foam_wisps * 0.68, 0.0, 0.94));

		// Subtle ambient water darkening directly underneath platform decks & close to pilings.
		vec2 q_raw = abs(abs(v_world.xz) - vec2(157.5, 157.5));
		float under_deck = (1.0 - smoothstep(72.0, 96.0, max(q_raw.x, q_raw.y)));
		float pile_ao = 1.0 - smoothstep(0.0, 14.0, d_all);
		under_rig_ao = 1.0 - max(under_deck * 0.30, pile_ao * 0.22);
	}

	// Distant satellite platforms & offshore tankers via generated runtime R8 mask.
	vec2 fuv_outer = v_world.xz / max(outer_foam_world_size, 1.0) + vec2(0.5);
	float outer_raw = 0.0;
	if (fuv_outer.x > 0.0 && fuv_outer.x < 1.0 && fuv_outer.y > 0.0 && fuv_outer.y < 1.0) {
		outer_raw = texture(outer_foam_mask, fuv_outer).r;
	}
	float surge = 0.70 + 0.30 * sin(TIME * 1.7 + v_world.x * 0.08 + v_world.z * 0.07 + lace * 2.2);
	float outer_foam = outer_raw * surge * (0.58 + 0.42 * foam_tex_a);
	foam = max(foam, outer_foam * 0.94);

	if (use_legacy_foam_mask) {
		vec2 fuv = v_world.xz / max(world_size, 1.0) + vec2(0.5);
		foam = max(foam, texture(foam_mask, fuv).r * 0.65);
	}

	// Subtle open-ocean wind whitecaps on steep swell crests only.
	float crest_mask = smoothstep(0.56, 0.92, swell_h * 0.55 + lace * 0.52);
	float whitecap = crest_mask * (0.12 + rain_wetness * 0.16) * (1.0 - smoothstep(220.0, 1100.0, dist));
	foam = clamp(max(foam, whitecap), 0.0, 1.0);

	// ---- Physical Schlick Fresnel sky reflections & deep North Sea color ----
	float ndv = clamp(dot(wn, V), 0.001, 1.0);
	float fres = clamp(0.02 + 0.98 * pow(max(1.0 - ndv, 0.0001), 4.4), 0.0, 1.0);

	vec3 L = normalize(sun_dir);
	vec3 refl = reflect(-V, wn);
	float refl_up = clamp(refl.y, 0.0001, 1.0);
	vec3 refl_sky = mix(sky_horizon_color, sky_zenith_color, pow(refl_up, 0.55));
	float sun_side = pow(max(dot(refl, L), 0.0001), 6.0) * 0.16 * (1.0 - rain_wetness * 0.6);
	refl_sky += sun_color * sun_side;

	float crest_tint = clamp(0.06 + max(swell_h, 0.0) * 0.22 + fres * 0.32, 0.0, 1.0);
	vec3 water_col = mix(deep_color, shallow_color, crest_tint) * under_rig_ao;
	water_col = mix(water_col, refl_sky * 0.54, fres * 0.74);
	vec3 col = mix(water_col, foam_color, foam * 0.92);

	// Crisp dual-lobe North Sea sun glitter (fp16-safe exponents, gated out inside foam).
	vec3 H = normalize(L + V);
	float ndh = clamp(dot(wn, H), 0.0001, 1.0);
	float glint_sharp = pow(ndh, 180.0) * 2.1 * (0.28 + 0.72 * ripple_att);
	float glint_broad = pow(ndh, 36.0) * 0.18 * (0.25 + 0.75 * ripple_att);
	float glint_gate = (1.0 - foam * 0.88) * (1.0 - rain_wetness * 0.52) * under_rig_ao;
	vec3 sun_glint = sun_color * (glint_sharp + glint_broad) * glint_gate;

	float horizon_fade = smoothstep(1150.0, 2750.0, dist);
	col = clamp(mix(col, sky_horizon_color, horizon_fade), vec3(0.0), vec3(1.5));

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.085, 0.24, horizon_fade), 0.86, foam);
	METALLIC = mix(0.08, 0.0, max(horizon_fade, foam));
	SPECULAR = (1.0 - horizon_fade) * (1.0 - foam * 0.85);
	EMISSION = clamp((refl_sky * fres * 0.22 * (1.0 - foam * 0.75) * under_rig_ao + sun_glint) * (1.0 - horizon_fade), vec3(0.0), vec3(3.2));
	ALPHA = 1.0 - smoothstep(2350.0, 2950.0, dist);
}
