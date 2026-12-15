shader_type sky;

// PC-level procedural atmospheric sky with Rayleigh/Mie horizon glow, crisp sun disc
// + corona, and two-layer drifting volumetric-style fBm clouds with sunlit silver lining.
// Single lightweight sky pass — maintains 60 FPS on iOS Metal and PC.

uniform vec3 sky_zenith_color : source_color = vec3(0.14, 0.34, 0.66);
uniform vec3 sky_horizon_color : source_color = vec3(0.68, 0.78, 0.89);
uniform vec3 ground_horizon_color : source_color = vec3(0.46, 0.48, 0.50);
uniform vec3 ground_bottom_color : source_color = vec3(0.18, 0.20, 0.22);
uniform vec3 cloud_lit_color : source_color = vec3(1.00, 0.98, 0.94);
uniform vec3 cloud_shadow_color : source_color = vec3(0.46, 0.54, 0.66);
uniform vec3 sun_tint : source_color = vec3(1.00, 0.92, 0.78);

uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_density : hint_range(0.0, 2.0) = 1.15;
uniform float cloud_speed : hint_range(0.0, 0.08) = 0.012;
uniform float haze_strength : hint_range(0.0, 1.0) = 0.35;
uniform float sun_energy : hint_range(0.0, 4.0) = 1.65;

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

float _fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * _noise2(p);
		p = rot * p * 2.04 + vec2(7.1, 13.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Atmospheric Rayleigh gradient (zenith -> horizon) + warm horizon band
	float up_t = clamp(y, 0.0, 1.0);
	float rayleigh = pow(up_t, 0.48);
	vec3 sky_col = mix(sky_horizon_color, sky_zenith_color, rayleigh);

	// Ground hemisphere
	float dn_t = clamp(-y, 0.0, 1.0);
	vec3 gnd_col = mix(ground_horizon_color, ground_bottom_color, pow(dn_t, 0.55));
	vec3 col = mix(gnd_col, sky_col, smoothstep(-0.04, 0.03, y));

	// Sun disc + Mie forward-scattering corona
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.45, 0.42, -0.78));
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie_wide = pow(sun_dot, 6.0) * 0.28 * sun_energy;
	float mie_tight = pow(sun_dot, 64.0) * 0.65 * sun_energy;
	float sun_disc = smoothstep(0.9991, 0.99975, sun_dot) * 4.2 * sun_energy;
	col += sun_tint * (mie_wide + mie_tight) * smoothstep(-0.12, 0.15, y);
	col += sun_tint * sun_disc;

	// Two-layer drifting clouds above horizon
	if (y > 0.015 && cloud_coverage > 0.02) {
		float proj = 1.0 / (y + 0.14);
		vec2 uv_low = dir.xz * proj * 0.58 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);
		vec2 uv_high = dir.xz * proj * 1.15 - vec2(TIME * cloud_speed * 0.6, -TIME * cloud_speed * 0.35);

		float c_low = _fbm4(uv_low);
		float c_high = _fbm4(uv_high * 1.35 + vec2(c_low * 0.65));

		float thresh = mix(0.72, 0.30, cloud_coverage);
		float d_low = smoothstep(thresh, thresh + 0.22, c_low);
		float d_high = smoothstep(thresh + 0.08, thresh + 0.38, c_high) * 0.55;
		float cloud_mask = clamp((d_low + d_high * (1.0 - d_low * 0.6)) * cloud_density, 0.0, 1.0);

		// Horizon aerial fade so clouds blend smoothly into distant mist
		float hor_fade = smoothstep(0.01, 0.14, y);
		cloud_mask *= hor_fade;

		// Self-shadowing + sunlit silver-lining rim around sun direction
		float sun_offset = _fbm4(uv_low + sun_dir.xz * 0.075);
		float lit_fac = clamp(0.55 + (c_low - sun_offset) * 1.85 + pow(sun_dot, 5.0) * 0.55, 0.0, 1.0);
		vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, lit_fac);
		float silver = pow(sun_dot, 12.0) * (1.0 - d_low * 0.65) * 0.85 * sun_energy;
		c_col += sun_tint * silver;

		// Subtle aerial haze tint near the horizon
		c_col = mix(sky_horizon_color, c_col, mix(1.0, hor_fade, haze_strength));
		col = mix(col, c_col, cloud_mask * 0.96);
	}

	// Soft horizon mist band
	float hor_mist = exp(-abs(y) * 14.0) * haze_strength;
	col = mix(col, sky_horizon_color * (1.0 + pow(sun_dot, 4.0) * 0.16), hor_mist * 0.55);

	COLOR = col;
}
