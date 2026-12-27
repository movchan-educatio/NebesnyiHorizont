shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Continuous anchored billowing smoke plume shader for Ruins chimneys and burn barrels.
// Base (UV.y = 0) stays 100% locked inside the chimney mouth / flame top so smoke NEVER detaches.

uniform vec3 smoke_color_base : source_color = vec3(0.22, 0.21, 0.20);
uniform vec3 smoke_color_tip : source_color = vec3(0.50, 0.49, 0.48);
uniform float alpha_max : hint_range(0.0, 1.0) = 0.62;
uniform float scroll_speed : hint_range(0.05, 3.0) = 0.42;
uniform vec2 wind_drift = vec2(12.0, -7.5);
uniform float sway_amp = 1.4;
uniform float phase_seed = 0.0;
uniform float warm_base_glow : hint_range(0.0, 2.0) = 0.0;
uniform vec3 warm_color : source_color = vec3(1.0, 0.44, 0.10);

varying float v_h;
varying vec2 v_uv;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_h = clamp(UV.y, 0.0, 1.0);
	v_uv = UV;
	// Smooth wind bend anchored strictly at v_h = 0 (zero displacement inside chimney/barrel).
	float bend = pow(v_h, 1.50);
	float t = TIME * 0.9 + phase_seed;
	float sway_x = sin(t + v_h * 4.2) * sway_amp * bend;
	float sway_z = cos(t * 0.83 + v_h * 3.7) * sway_amp * 0.8 * bend;
	// Billowing radial vertex displacement breaks up any geometric cone silhouette.
	float puff_t = TIME * scroll_speed * 1.15;
	float p_a = vnoise(vec2(mod(UV.x * 4.0, 4.0), v_h * 3.4 - puff_t + phase_seed));
	float p_b = vnoise(vec2(mod(UV.x * 8.0 + 2.3, 8.0), v_h * 6.8 - puff_t * 1.4 - phase_seed));
	float rad_puff = ((p_a * 0.65 + p_b * 0.35) - 0.45) * (0.55 + sway_amp * 0.65) * smoothstep(0.02, 0.35, v_h);
	vec3 radial_n = normalize(vec3(NORMAL.x, 0.0, NORMAL.z) + vec3(0.0001, 0.0, 0.0));
	VERTEX += radial_n * rad_puff;
	VERTEX.x += wind_drift.x * bend + sway_x;
	VERTEX.z += wind_drift.y * bend + sway_z;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float t = TIME * scroll_speed;
	// Seamless horizontal tiling around cylinder circumference (integer frequency in UV.x).
	vec2 p1 = vec2(v_uv.x * 4.0, v_h * 3.6 - t + phase_seed * 0.37);
	vec2 p2 = vec2(v_uv.x * 8.0 + 3.1, v_h * 7.4 - t * 1.48 - phase_seed * 0.21);
	vec2 p3 = vec2(v_uv.x * 12.0 + 5.7, v_h * 11.2 - t * 1.95 + phase_seed * 0.13);
	float n1 = vnoise(vec2(mod(p1.x, 4.0), p1.y));
	float n2 = vnoise(vec2(mod(p2.x, 8.0), p2.y));
	float n3 = vnoise(vec2(mod(p3.x, 12.0), p3.y));
	float billow = n1 * 0.50 + n2 * 0.33 + n3 * 0.17;

	// Strong view-facing Fresnel fade completely erases hard cone silhouette borders.
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float ndv = abs(dot(N, V));
	float edge_soft = pow(smoothstep(0.22, 0.88, ndv), 1.65);
	// Perturb edge threshold with turbulence so plume border reads as fluffy ragged clouds.
	float ragged = smoothstep(0.24, 0.78, billow + (ndv - 0.48) * 0.55 + (1.0 - v_h) * 0.14);

	float base_in = smoothstep(0.0, 0.09, v_h);
	float top_out = pow(1.0 - smoothstep(0.28, 1.0, v_h), 1.25);

	vec3 col = mix(smoke_color_base, smoke_color_tip, smoothstep(0.06, 0.74, v_h));
	// Warm fire underglow at the root of barrel smoke so fire->smoke blends naturally.
	if (warm_base_glow > 0.01) {
		float glow_w = (1.0 - smoothstep(0.0, 0.28, v_h)) * warm_base_glow * (0.65 + 0.35 * n2);
		col = mix(col, warm_color, clamp(glow_w * 0.55, 0.0, 0.75));
	}
	// Subtle internal self-shadowing across billowing puffs.
	col *= mix(0.76, 1.14, n1 * 0.65 + n2 * 0.35);

	float alpha = clamp(base_in * top_out * edge_soft * ragged * alpha_max, 0.0, 0.88);
	ALBEDO = col;
	ALPHA = alpha;
}
