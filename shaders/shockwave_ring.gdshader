shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Lightweight procedural ground/air explosion shockwave ring for iOS Metal.
// Combines a brief HDR pressure lip (subtle AgX bloom) with a dusty trailing skirt.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 2.0) = 1.0;
uniform float seed : hint_range(0.0, 64.0) = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.84, 0.56, 1.0);
uniform vec4 dust_color : source_color = vec4(0.62, 0.54, 0.43, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring_r = mix(0.22, 0.88, progress);
	if (r >= 0.98 || r < ring_r - 0.46 || r > ring_r + 0.36) {
		discard;
	}

	float ang = atan(p.y, p.x);
	float wobble = 0.032 * sin(ang * 7.0 + seed)
			+ 0.018 * cos(ang * 13.0 - seed * 1.3);
	float rw = r + wobble;

	float delta_r = rw - ring_r;

	// Crisp hot leading lip fading rapidly in the first 45% of expansion.
	float d_hot = delta_r / 0.038;
	float hot_lip = exp(-(d_hot * d_hot));
	float hot_life = 1.0 - smoothstep(0.04, 0.45, progress);
	float hot_term = hot_lip * hot_life;

	// Wider trailing dusty shock skirt.
	float skirt_width = mix(0.085, 0.145, progress);
	float skirt_center = ring_r - 0.055;
	float d_skirt = (rw - skirt_center) / skirt_width;
	float dust_band = exp(-(d_skirt * d_skirt));
	float ang_noise = 0.78 + 0.22 * sin(ang * 9.0 + seed * 1.7 + rw * 12.0);
	float dust_term = dust_band * ang_noise * (0.54 + 0.28 * smoothstep(0.1, 0.55, progress));

	float edge_mask = (1.0 - smoothstep(0.84, 0.98, r)) * smoothstep(0.05, 0.16, r);
	float env_in = smoothstep(0.0, 0.08, progress);
	float env_out = pow(max(1.0 - progress, 0.0001), 1.32);
	float envelope = env_in * env_out;

	float color_mix = clamp(hot_term * 1.35, 0.0, 1.0);
	vec3 hdr_core = core_color.rgb * (1.0 + 0.65 * hot_life);
	ALBEDO = mix(dust_color.rgb, hdr_core, color_mix);
	ALPHA = clamp((hot_term * 0.95 + dust_term) * edge_mask * envelope * intensity, 0.0, 0.95);
}
