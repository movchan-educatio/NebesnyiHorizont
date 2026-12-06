shader_type canvas_item;
render_mode unshaded;

// Lens water beads & gentle glass streaks for FPV optics.
// Droplet grid stays fixed to camera glass orientation (never spins or flips upside down
// during high-angle rolls/dives); only horizontal airspeed drift & gravity slide animate.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float drift_x : hint_range(-0.25, 0.25) = 0.0;
uniform float aspect = 1.7778;
uniform float slide_offset = 0.0;
uniform float refract_strength : hint_range(0.0, 0.08) = 0.022;

float rain_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p.yx + 34.23);
	return fract(p.x * p.y);
}

// Evaluates a natural subtle water bead on camera glass without hard cartoon rings.
vec4 optical_bead(vec2 d, float r, float stretch_y) {
	float sag = mix(1.0 + stretch_y, 1.0 - stretch_y * 0.22,
			clamp(d.y / max(r, 0.001) * 0.5 + 0.5, 0.0, 1.0));
	vec2 dn = vec2(d.x, d.y / max(sag, 0.60));
	float dist = length(dn);
	if (dist >= r * 1.02) {
		return vec4(0.0);
	}
	float u = clamp(dist / max(r, 0.0001), 0.0, 1.0);
	float dome = sqrt(max(0.0, 1.0 - u * u));
	float inside = 1.0 - smoothstep(0.76, 1.0, u);
	vec2 lens_dir = (-dn / max(r, 0.0001)) * (0.35 + 0.65 * dome) * inside;

	// Very soft meniscus edge shading (-6%) and tiny natural upper highlight.
	float rim = smoothstep(0.74, 0.92, u) * (1.0 - smoothstep(0.92, 1.02, u));
	vec2 n_dir = dn / max(dist, 0.0001);
	float glint = smoothstep(0.45, 0.78, u) * (1.0 - smoothstep(0.80, 0.96, u))
			* pow(clamp(dot(n_dir, vec2(-0.58, -0.81)), 0.0, 1.0), 6.0);
	return vec4(lens_dir, inside, glint * 0.65 - rim * 0.14);
}

void rain_layer(vec2 uv_glass, float scale, float slide, float seed, float exist_thresh,
		float r_min, float r_max, float has_wake,
		out vec2 out_lens, out float out_rim, out float out_spec, out float out_mask) {
	float bounded_slide = mod(slide, 256.0);
	vec2 p = uv_glass * scale;
	p.x += drift_x * scale * 0.12;
	p.y -= bounded_slide;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;

	out_lens = vec2(0.0);
	out_rim = 0.0;
	out_spec = 0.0;
	out_mask = 0.0;

	float rnd = rain_hash(mod(id, 128.0) + seed);
	if (rnd < exist_thresh) {
		return;
	}
	float r = mix(r_min, r_max, pow(rain_hash(mod(id, 128.0) + seed + 7.13), 1.5));
	// Keep droplet + compact 2-bead wake strictly within cell bounds [-0.46, 0.46] so zero clipping occurs.
	float margin = r * (1.0 + has_wake * 1.1);
	float max_jit = max(0.03, 0.42 - margin);
	vec2 jrnd = vec2(
			rain_hash(mod(id, 128.0) * 1.9 + seed + 13.7),
			rain_hash(mod(id, 128.0) * 2.7 + seed + 29.1)) - 0.5;
	float wobble = has_wake * sin(bounded_slide * 1.5 + rnd * 19.0) * 0.018;
	vec2 d = f - vec2(jrnd.x * (max_jit * 2.0) + wobble, jrnd.y * max_jit);

	vec4 b = optical_bead(d, r, has_wake * 0.18);
	vec2 lens = b.xy;
	float rim = max(0.0, -b.w);
	float spec = max(0.0, b.w);
	float mask = b.z;

	if (has_wake > 0.5) {
		for (int wi = 1; wi <= 2; wi++) {
			float wf = float(wi);
			float w_rad = r * (0.46 - wf * 0.12);
			vec2 w_off = vec2(-wobble * 0.4 * wf, r * (1.05 + wf * 0.58));
			vec2 wd = d - w_off;
			vec4 sat = optical_bead(wd, w_rad, 0.08);
			float fade = 1.0 - wf * 0.30;
			lens += sat.xy * 0.45 * fade;
			rim = max(rim, max(0.0, -sat.w) * 0.5 * fade);
			spec = max(spec, max(0.0, sat.w) * 0.5 * fade);
			mask = max(mask, sat.z * fade);
		}
	}

	out_lens = lens;
	out_rim = rim;
	out_spec = spec;
	out_mask = mask;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (intensity <= 0.001) {
		COLOR = vec4(textureLod(screen_texture, uv, 0.0).rgb, 1.0);
	} else {
		vec2 glass_uv = (uv - 0.5) * vec2(aspect, 1.0);
		float len = length(glass_uv);

		// Keep the central 45% optical cone mostly clear for crisp aiming and flight.
		float edge_bias = smoothstep(0.18, 0.56, len);
		float med_thresh = mix(0.955, 0.855, edge_bias) - intensity * 0.05;
		float fine_thresh = mix(0.940, 0.820, edge_bias) - intensity * 0.05;

		vec2 lens_a; float rim_a; float spec_a; float mask_a;
		vec2 lens_b; float rim_b; float spec_b; float mask_b;

		rain_layer(glass_uv, 5.2, slide_offset * 0.55, 11.3, med_thresh, 0.075, 0.145, 1.0,
				lens_a, rim_a, spec_a, mask_a);
		rain_layer(glass_uv + vec2(0.37, 0.21), 10.4, slide_offset * 0.32, 47.7, fine_thresh, 0.055, 0.105, 0.0,
				lens_b, rim_b, spec_b, mask_b);

		vec2 refract_off = lens_a * 0.95 + lens_b * 0.55;
		float drop_cov = clamp(max(mask_a, mask_b * 0.78), 0.0, 1.0);
		vec2 screen_uv = clamp(uv + refract_off * refract_strength * intensity,
				vec2(0.001), vec2(0.999));

		vec3 col = textureLod(screen_texture, screen_uv, 0.0).rgb;
		float rim = max(rim_a, rim_b * 0.75);
		col *= (1.0 - clamp(rim * 0.20 * intensity, 0.0, 0.09));

		float spec = max(spec_a, spec_b * 0.65);
		float scene_luma = clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.16, 1.0);
		col += vec3(0.88, 0.93, 0.98) * (spec * 0.14 * scene_luma * intensity) * drop_cov;

		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	}
}
