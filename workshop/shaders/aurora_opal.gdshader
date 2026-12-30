shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform int finish_id;
uniform int finish_zone;
uniform vec3 base_color : source_color;
uniform mat4 drone_space_xf;
uniform float center_y;
uniform vec3 indigo : source_color = vec3(0.094, 0.122, 0.290);
uniform vec3 jade : source_color = vec3(0.180, 1.0, 0.710);
uniform vec3 cyan : source_color = vec3(0.133, 0.827, 1.0);
uniform vec3 violet : source_color = vec3(0.616, 0.306, 0.867);
varying vec3 pos;
varying vec3 eye;

void vertex() {
	pos = (drone_space_xf * vec4(VERTEX, 1.0)).xyz;
	// Project the eye into the same rest space. Compute once per vertex.
	vec3 v = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = normalize(mat3(drone_space_xf) * (transpose(mat3(MODELVIEW_MATRIX)) * v));
}

float curtain(vec3 p, float t) {
	float wave = 0.33 * sin(p.z + t + 0.6 * sin(p.x - t)) + 0.16 * sin(1.32 * p.x + p.z * 1.62 - t);
	float d = abs(p.y + 0.26 * sin(p.x + t) + wave);
	float w = max(0.025, fwidth(d));
	float core = 1.0 - smoothstep(0.0, 0.068 + w, d);
	float veil = 1.0 - smoothstep(0.0, 0.43, d);
	float silk = 1.0 - smoothstep(0.0, 0.026 + w, abs(d - 0.094 - wave * 0.13));
	return (0.55 * core + 0.36 * veil + 0.17 * silk) * (1.0 - smoothstep(0.12, 0.54, w));
}

void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = edge * edge;
	vec3 p = (pos - vec3(0.0, center_y, 0.0)) * vec3(26.0, 32.0, 24.0);
	float t = TIME * 0.32;
	float front = curtain(p + eye * 0.12, t);
	float back = curtain(p * vec3(0.89, 1.05, 0.8) + vec3(0.39, 0.12, 0.28) + eye * 0.29, t * 0.79);
	float shift = 0.5 + 0.5 * sin(p.z * 0.88 + p.x + eye.x * 1.2 + t);
	float flare = smoothstep(0.66, 1.0, sin(p.x * 1.9 + p.z * 1.4 - t * 3.0));
	vec3 ribbons = mix(cyan, jade, shift) * front + mix(violet, cyan, shift * 0.22) * back;
	ribbons *= (0.29 + 0.49 * flare) * (finish_zone == 1 ? 1.0 : 0.57);
	// Pearl glints follow the subsurface folds instead of isolated bright pixels.
	float sheen = smoothstep(0.35, 0.96, front + back * 0.5) * (0.12 + 0.33 * rim);

	ALBEDO = mix(base_color, indigo, shift) + ribbons * 0.042;
	METALLIC = 0.18;
	ROUGHNESS = 0.15 + 0.03 * (front - back);
	CLEARCOAT = 0.9;
	CLEARCOAT_ROUGHNESS = 0.1;
	EMISSION = indigo * 0.25 + ribbons * 0.74 + mix(violet, cyan, shift) * rim * 0.16
		+ vec3(0.57, 0.78, 1.0) * sheen;
	ALPHA = 0.93 + 0.065 * rim;
}
