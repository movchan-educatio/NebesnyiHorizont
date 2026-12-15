shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Lightweight GPU vertex-wave cloth shader for flapping flags and windsocks.
uniform vec4 flag_color_top : source_color = vec4(0.08, 0.36, 0.78, 1.0);
uniform vec4 flag_color_bottom : source_color = vec4(0.95, 0.80, 0.12, 1.0);
uniform float wind_speed : hint_range(0.5, 12.0) = 5.2;
uniform float wave_amp : hint_range(0.02, 0.45) = 0.16;

void vertex() {
	float pin = clamp(UV.x, 0.0, 1.0);
	float w1 = sin(TIME * wind_speed - UV.x * 7.5 + UV.y * 1.4);
	float w2 = sin(TIME * (wind_speed * 1.65) - UV.x * 13.0) * 0.35;
	VERTEX.z += (w1 + w2) * wave_amp * pin * pin;
	VERTEX.y += cos(TIME * wind_speed * 0.85 - UV.x * 5.0) * wave_amp * 0.25 * pin;
}

void fragment() {
	vec3 col = mix(flag_color_top.rgb, flag_color_bottom.rgb, step(0.5, UV.y));
	// Subtle fabric weave variation
	float weave = 0.94 + 0.06 * sin(UV.x * 90.0) * sin(UV.y * 60.0);
	ALBEDO = col * weave;
	ROUGHNESS = 0.82;
	SPECULAR = 0.18;
	BACKLIGHT = col * 0.28;
}
