shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform int finish_id;
uniform int finish_zone;
uniform bool opal;
uniform vec3 base_color : source_color;
uniform vec4 band_axis = vec4(0.0);
varying float height;

void vertex() {
	height = dot(band_axis, vec4(VERTEX, 1.0));
}

void fragment() {
	float edge = 1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float rim = edge * edge;
	vec3 light = opal ? mix(vec3(0.03, 1.0, 0.69), vec3(0.49, 0.11, 1.0), edge)
		: mix(vec3(0.16, 0.57, 1.0), vec3(0.82, 0.95, 1.0), edge);
	ALBEDO = base_color;
	METALLIC = 0.90;
	ROUGHNESS = 0.21;
	EMISSION = light * rim * 0.09;
	if (finish_zone == 2) {
		METALLIC = 0.0;
		ROUGHNESS = 0.85;
		EMISSION = vec3(0.0);
	} else if (finish_zone == 4) {
		vec3 oxide = mix(vec3(0.034, 0.11, 0.12), vec3(0.18, 0.064, 0.21), edge);
		ALBEDO = opal ? mix(base_color * 0.38, oxide, 0.4 + 0.51 * edge) : base_color * 0.76;
		ROUGHNESS = opal ? 0.23 : 0.125;
		float d = abs(height - 0.31);
		float ring = 1.0 - smoothstep(0.004, 0.024 + min(fwidth(height), 0.08), d);
		float glow = 1.0 - smoothstep(0.0, 0.11, d);
		EMISSION = light * (0.008 + rim * 0.09 + 0.10 * glow + ring * (0.37 + 0.09 * sin(TIME * 3.2)));
	} else if (finish_zone == 11) {
		float pulse = 0.81 + 0.19 * sin(TIME * 2.1);
		EMISSION = light * (0.27 + edge * 0.66) * pulse;
	}
}
