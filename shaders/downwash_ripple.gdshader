shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Lightweight procedural concentric water-ripple rings for rotor downwash (< 4 m AGL).
// Zero texture fetches and zero depth/screen reads (< 0.03 ms on Apple Metal).

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.42;
uniform float seed : hint_range(0.0, 64.0) = 0.0;
uniform vec4 ripple_color : source_color = vec4(0.76, 0.86, 0.92, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float r1 = mix(0.24, 0.90, progress);
	if (r >= 0.98 || r < 0.10 || r > r1 + 0.15 || r < r1 - 0.46) {
		discard;
	}

	float ang = atan(p.y, p.x);
	// Subtle organic surface perturbation (avoids star/flower aliasing).
	float wobble = 0.008 * sin(ang * 5.0 + seed + TIME * 3.2)
			+ 0.005 * cos(ang * 9.0 - seed * 1.7 + TIME * 2.1);
	float rw = r + wobble;

	float r2 = r1 - mix(0.12, 0.18, progress);
	float r3 = r1 - mix(0.24, 0.34, progress);

	float d1 = (rw - r1) / 0.036;
	float d2 = (rw - r2) / 0.032;
	float d3 = (rw - r3) / 0.030;
	float ring1 = exp(-(d1 * d1));
	float ring2 = exp(-(d2 * d2)) * 0.58;
	float ring3 = exp(-(d3 * d3)) * 0.32 * smoothstep(0.22, 0.48, progress);

	float waves = clamp(ring1 + ring2 + ring3, 0.0, 1.0);
	float shimmer = 0.78 + 0.22 * sin(ang * 7.0 + seed * 2.3 + rw * 10.0);

	float inner_mask = smoothstep(0.10, 0.28, r);
	float outer_mask = 1.0 - smoothstep(0.76, 0.98, r);
	float life_fade = sin(clamp(progress, 0.0, 1.0) * 3.14159265)
			* pow(max(1.0 - progress, 0.0001), 0.75);

	ALBEDO = ripple_color.rgb * shimmer;
	ALPHA = clamp(waves * inner_mask * outer_mask * life_fade * intensity * 0.48, 0.0, 0.46);
}
