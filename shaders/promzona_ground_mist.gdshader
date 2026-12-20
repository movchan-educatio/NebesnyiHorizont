shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Ultra-light ALU-only morning lowland ground mist shader for Promzona / Plavni (iOS Metal).
// - Zero texture reads and zero DEPTH_TEXTURE fetches (TBDR safe).
// - Smooth elliptical fade, grazing angle fade, and camera distance fade.
// - Forward golden morning sun scattering through silver-blue mist.

uniform vec3 mist_color_cool : source_color = vec3(0.74, 0.82, 0.90);
uniform vec3 mist_color_warm : source_color = vec3(0.98, 0.89, 0.74);
uniform vec3 sun_dir = vec3(0.68, 0.41, 0.61);
uniform float base_alpha : hint_range(0.0, 0.5) = 0.105;
uniform float drift_speed : hint_range(0.0, 2.0) = 0.24;
uniform float mist_alpha_scale : hint_range(0.0, 2.0) = 1.0;

varying vec3 v_world;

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
}

void fragment() {
	vec2 d = UV - vec2(0.5);
	float radial = pow(clamp(1.0 - dot(d, d) * 4.0, 0.0, 1.0), 1.85);

	// Dual-octave drifting wispy turbulence in world XZ space.
	vec2 drift = vec2(TIME * drift_speed * 0.35, TIME * drift_speed * 0.12);
	float n1 = vnoise2(v_world.xz * 0.024 + drift + vec2(COLOR.r * 11.3, COLOR.g * 7.1));
	float n2 = vnoise2(v_world.xz * 0.058 - drift * 1.45 + vec2(19.7, 3.4));
	float wisp = smoothstep(0.22, 0.86, n1 * 0.62 + n2 * 0.38);

	// Soften at grazing view angles so horizontal sheets never read as flat paper cards.
	float view_angle_fade = smoothstep(0.04, 0.34, abs(dot(NORMAL, VIEW)));

	float cam_dist = length(v_world - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(14.0, 44.0, cam_dist);
	float far_fade = 1.0 - smoothstep(320.0, 560.0, cam_dist);

	vec3 view_dir = normalize(v_world - CAMERA_POSITION_WORLD);
	float sun_scatter = pow(max(dot(view_dir, normalize(sun_dir)), 0.0), 3.0);
	vec3 col = mix(mist_color_cool, mist_color_warm, clamp(sun_scatter * 0.72, 0.0, 0.78));

	ALBEDO = col;
	float alpha = radial * wisp * view_angle_fade * near_fade * far_fade
			* base_alpha * COLOR.a * mist_alpha_scale * (1.0 + sun_scatter * 0.24);
	ALPHA = clamp(alpha, 0.0, 0.24);
}
