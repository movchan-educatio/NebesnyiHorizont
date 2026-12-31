shader_type spatial;
render_mode blend_mix, unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

// Lightweight horizon heat haze / aerial perspective skirt for Airport (iOS Metal).
// Zero extra VRAM textures and zero screen-texture copies (TBDR safe).

uniform vec3 haze_color_cool : source_color = vec3(0.72, 0.80, 0.89);
uniform vec3 haze_color_warm : source_color = vec3(0.95, 0.85, 0.70);
uniform vec3 sun_dir = vec3(-0.76, 0.40, 0.51);
uniform float base_alpha : hint_range(0.0, 0.85) = 0.42;
uniform float shimmer_strength : hint_range(0.0, 0.6) = 0.24;
uniform float shimmer_speed : hint_range(0.0, 3.0) = 0.85;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.y = 0 at top edge, 1 at ground horizon bottom on open CylinderMesh.
	float h_band = pow(clamp(UV.y, 0.0, 1.0), 1.85);
	float top_soft = smoothstep(0.0, 0.22, UV.y);

	// Subtle rising thermal shimmer waves hugging the horizon.
	float w1 = sin(UV.x * 75.3982 + TIME * shimmer_speed * 0.9) * 0.5 + 0.5;
	float w2 = sin(UV.x * 138.2301 - UV.y * (14.0 + 4.0 * w1) + TIME * shimmer_speed * 1.45) * 0.5 + 0.5;
	float shimmer = mix(1.0, 0.76 + 0.30 * w1 + 0.14 * w2, shimmer_strength * h_band);

	vec3 view_dir = normalize(v_world - CAMERA_POSITION_WORLD);
	vec3 sdir = normalize(sun_dir);
	float sun_dot = pow(max(dot(view_dir, sdir), 0.0), 4.0);
	vec3 col = mix(haze_color_cool, haze_color_warm, clamp(sun_dot * 0.68, 0.0, 0.68));

	// Smooth distance fade so approaching the airfield perimeter never pops.
	float cam_dist = length(v_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_fade = smoothstep(260.0, 760.0, cam_dist);

	ALBEDO = col;
	ALPHA = clamp(h_band * top_soft * base_alpha * shimmer * dist_fade * (1.0 + sun_dot * 0.18), 0.0, 0.46);
}
