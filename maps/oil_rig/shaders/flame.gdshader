// Animated roaring offshore gas-flare flame for Godot 4 / mobile (iOS Metal 60 FPS).
// Organic wind-whipped hydrocarbon flame with billowing vertex turbulence, incandescent core,
// Fresnel edge dissolution (zero rigid cone outline!), and glowing amber-crimson tongues.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 core_color : source_color = vec3(1.0, 0.97, 0.76);
uniform vec3 hot_color : source_color = vec3(1.0, 0.64, 0.14);
uniform vec3 tip_color : source_color = vec3(0.95, 0.16, 0.015);
uniform float flame_base = 74.0;
uniform float flame_height = 14.0;
uniform float speed = 3.2;

varying float v_h;
varying float v_wrap;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_h = clamp((VERTEX.y - flame_base) / max(flame_height, 0.1), 0.0, 1.0);
	vec2 dir = normalize(vec2(VERTEX.x - 55.0, VERTEX.z) + vec2(0.0001));
	v_wrap = dot(dir, vec2(1.4, 1.8));
	float t = TIME * speed;
	// Wind-whipped bend anchored strictly at burner nozzle (v_h = 0).
	float bend = pow(v_h, 1.45);
	float gust = 1.0 + 0.35 * sin(t * 0.72 + v_h * 2.5);
	float sway_x = (2.2 * gust + sin(t * 2.1 + v_h * 5.2) * 0.95) * bend;
	float sway_z = (-1.4 * gust + cos(t * 1.8 + v_h * 4.7) * 0.85) * bend;
	// Radial billowing turbulence breaks rigid cone silhouette into licking flames.
	float puff = vnoise(vec2(v_wrap * 1.8, v_h * 4.5 - t * 1.35)) - 0.45;
	vec3 rad_n = normalize(vec3(NORMAL.x, 0.0, NORMAL.z) + vec3(0.0001, 0.0, 0.0));
	VERTEX += rad_n * (puff * 1.35 * smoothstep(0.04, 0.45, v_h));
	VERTEX.x += sway_x;
	VERTEX.z += sway_z;
}

void fragment() {
	float t = TIME * speed;
	float u_wrap = v_wrap;
	float n1 = vnoise(vec2(u_wrap * 1.3, v_h * 4.4 - t * 1.45));
	float n2 = vnoise(vec2(u_wrap * 2.6 + 4.1, v_h * 8.8 - t * 2.15));
	float n3 = vnoise(vec2(u_wrap * 4.2 - 2.3, v_h * 13.5 - t * 2.8));
	float billow = n1 * 0.50 + n2 * 0.34 + n3 * 0.16;

	// Strong view-facing Fresnel fade dissolves geometric cone borders completely.
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float ndv = abs(dot(N, V));
	float edge_fade = pow(smoothstep(0.16, 0.82, ndv), 1.35);

	// Ragged flickering flame tongues tapering cleanly at the tip.
	float h_turb = clamp(v_h + (billow - 0.50) * 0.48, 0.0, 1.0);
	float tongue = smoothstep(0.18, 0.72, (1.0 - h_turb) * 1.15 + (billow - 0.42) * 0.65);
	float root_anchor = smoothstep(0.0, 0.08, v_h);

	vec3 col = mix(core_color, hot_color, smoothstep(0.04, 0.42, h_turb));
	col = mix(col, tip_color, smoothstep(0.38, 0.88, h_turb));

	float alpha = clamp(tongue * edge_fade * (0.28 + 0.72 * root_anchor) * (0.65 + 0.35 * n2), 0.0, 0.96);
	ALBEDO = col;
	EMISSION = col * mix(3.8, 1.4, h_turb) * edge_fade;
	float edge = smoothstep(0.0, 0.17, tongue) * (1.0 - smoothstep(0.85, 1.0, v_h));
	ALPHA = alpha * edge * smoothstep(0.35, 2.2, -VERTEX.z);
}
