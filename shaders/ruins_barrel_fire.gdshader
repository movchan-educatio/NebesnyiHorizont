shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// Animated open-barrel fire shader for Ruins (iOS Metal 60 FPS).
// Rooted inside the open barrel cavity (UV.y = 0) with lively turbulent tongues and zero gap.

uniform vec3 hot_color : source_color = vec3(1.0, 0.95, 0.64);
uniform vec3 mid_color : source_color = vec3(1.0, 0.44, 0.06);
uniform vec3 tip_color : source_color = vec3(0.82, 0.11, 0.01);
uniform float speed : hint_range(0.5, 8.0) = 3.8;
uniform float intensity : hint_range(1.0, 8.0) = 3.8;
uniform float phase_seed = 0.0;

varying float v_h;
varying vec2 v_uv;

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
	float h2 = v_h * v_h;
	float t = TIME * speed + phase_seed;
	// Zero sway at v_h = 0 so flame base stays locked inside the open barrel rim.
	VERTEX.x += (sin(t * 1.4 + v_h * 5.2) * 0.09 + cos(t * 2.3 + v_h * 8.0) * 0.04) * h2;
	VERTEX.z += (cos(t * 1.2 + v_h * 4.8) * 0.08 + sin(t * 2.1 + v_h * 7.5) * 0.04) * h2;
}

void fragment() {
	float t = TIME * speed + phase_seed;
	float edge_x = sin(clamp(v_uv.x, 0.0, 1.0) * 3.14159265);
	float n1 = vnoise(vec2(v_uv.x * 3.6 + 1.2, v_h * 4.4 - t));
	float n2 = vnoise(vec2(v_uv.x * 7.2 - 2.4, v_h * 8.6 - t * 1.65));
	float turb = n1 * 0.65 + n2 * 0.35;

	// Shaped flame silhouette: wide glowing core inside barrel, narrowing into flickering tongues.
	float shoulder = edge_x + (n2 - 0.5) * v_h * 0.44;
	float width_env = smoothstep(0.03 + v_h * 0.29, 0.92, shoulder) * smoothstep(0.0, 0.28, edge_x);
	float tongue = 0.38 + turb * 0.58;
	float height_cut = 1.0 - smoothstep(tongue - 0.23, tongue + 0.04, v_h);
	float base_in = smoothstep(0.0, 0.06, v_h);
	float flame_mask = width_env * height_cut * base_in * (0.58 + 0.55 * turb);

	float temp = clamp(v_h * 1.15 - (turb - 0.5) * 0.36, 0.0, 1.0);
	vec3 col = mix(hot_color, mid_color, smoothstep(0.04, 0.50, temp));
	col = mix(col, tip_color, smoothstep(0.45, 0.95, temp));

	float core = smoothstep(0.72, 0.99, edge_x) * (1.0 - smoothstep(0.2, 0.55, temp));
	ALBEDO = mix(col, hot_color, core) * intensity * (0.87 + core * 0.38);
	ALPHA = clamp(flame_mask * 1.15, 0.0, 1.0) * smoothstep(0.12, 0.45, -VERTEX.z);
}
