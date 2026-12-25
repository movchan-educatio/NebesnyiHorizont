shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

// Subtle rim highlight overlay for selected 3D drone components.
// Center facing pixels remain 0.0 so the real paint color & PBR material are never distorted.

uniform vec3 highlight_color : source_color = vec3(0.212, 0.851, 1.0);
uniform float rim_power : hint_range(1.2, 6.0) = 2.6;
uniform float intensity : hint_range(0.0, 1.5) = 0.55;
uniform float pulse_speed : hint_range(0.0, 8.0) = 2.6;

void fragment() {
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, rim_power);
	float pulse = 0.82 + 0.18 * sin(TIME * pulse_speed);
	ALBEDO = highlight_color * (fresnel * intensity * pulse);
	ALPHA = clamp(fresnel * intensity * pulse, 0.0, 0.85);
}
