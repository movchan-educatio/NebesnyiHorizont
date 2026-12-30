shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert, specular_schlick_ggx;

uniform int finish_id;
uniform int finish_zone;
uniform bool opal;
uniform bool legacy_profile;
uniform vec3 base_color : source_color;
uniform mat4 drone_space_xf;
varying vec3 pos;

void vertex() {
	// Both the blade and its separate tip use the same rest-space field.
	// It follows the rotor during spin without any per-frame CPU updates.
	pos = (drone_space_xf * vec4(VERTEX, 1.0)).xyz;
	if (legacy_profile) {
		// Reconstruct the twist on old unit-diameter props with split normals.
		vec3 tangent = cross(vec3(0.0, 1.0, 0.0), VERTEX);
		float r = max(length(tangent), 0.001);
		NORMAL = normalize(vec3(0.0, 1.0, 0.0) + tangent * ((0.44 - 0.53 * r) / r));
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	n = dot(n, VIEW) < 0.0 ? -n : n;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float rim = edge * edge;
	vec3 p = pos * 28.0;
	float t = TIME * 0.35;
	vec3 wave = sin(p.yzx + p.zxy * 0.53 + vec3(t, -t, t * 0.6));
	float flow = dot(p, vec3(0.64, 0.91, -0.52)) + dot(wave, vec3(0.62, -0.39, 0.43));
	float aa = min(fwidth(flow), 0.65);
	float fade = 1.0 - smoothstep(0.17, 0.64, aa);
	if (opal) {
		float shift = 0.5 + 0.5 * sin(p.x + p.z * 0.88 + t + edge);
		vec3 silk = mix(vec3(0.016, 0.65, 1.0), vec3(0.027, 1.0, 0.46), shift);
		vec3 violet = vec3(0.34, 0.076, 0.72);
		float d = abs(sin(flow + 0.19 * edge));
		float veil = 1.0 - smoothstep(0.0, 0.39 + aa, d);
		float thread = 1.0 - smoothstep(0.0, 0.095 + aa, d);
		float fold = abs(sin(flow + 0.34 + wave.x * 0.29 + 0.38 * edge));
		float back = 1.0 - smoothstep(0.0, 0.39 + aa, fold);
		ALBEDO = mix(base_color, vec3(0.01, 0.016, 0.069), shift);
		ROUGHNESS = 0.22;
		METALLIC = 0.22;
		CLEARCOAT = 0.84;
		EMISSION = (silk * (0.11 * veil + 0.17 * thread) + violet * back * 0.27) * fade
			+ mix(violet, silk, shift) * rim * 0.17;
	} else {
		vec3 folds = sin(p * 2.7 + wave * 1.8 - t);
		n = normalize(n + wave * 0.065 + folds * 0.024);
		float bend = dot(abs(fract(p * 1.34 + wave * 0.35) - 0.5), vec3(0.28, -0.17, 0.15));
		float d = abs(sin(flow + bend + 0.14 * folds.z));
		float vein = 1.0 - smoothstep(0.0, 0.023 + aa, d);
		float halo = 1.0 - smoothstep(0.0, 0.13, d);
		float pulse = 0.69 + 0.24 * sin(TIME * 1.95 - length(pos.xz) * 19.0);
		ALBEDO = base_color * (0.81 + 0.19 * wave.y);
		ROUGHNESS = 0.14;
		METALLIC = 0.97;
		CLEARCOAT = 0.23;
		EMISSION = vec3(0.63, 0.86, 1.0) * (0.016 + rim * 0.14 + fade * vein * pulse)
			+ vec3(0.05, 0.32, 0.95) * halo * fade * 0.16;
	}
	NORMAL = n;
	CLEARCOAT_ROUGHNESS = 0.14;
}
