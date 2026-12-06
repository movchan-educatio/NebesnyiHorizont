shader_type canvas_item;
render_mode unshaded;

// Mobile-safe realistic water droplets on the FPV camera lens.
// Uses only hint_screen_texture (single pass, no depth/normal sampler) and bounded fract()
// coordinates so droplets stay sharp forever with zero temporal drift.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float speed_factor : hint_range(0.0, 2.5) = 1.0;
uniform vec2 flow_dir = vec2(0.0, 1.0);
uniform float aspect = 1.7778;
uniform float time_offset = 0.0;
uniform float refract_strength : hint_range(0.0, 0.14) = 0.075;

float rain_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p.yx + 34.23);
	return fract(p.x * p.y);
}

vec2 rot2d(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Evaluates a single convex lens water droplet:
// xy = normal refraction offset, z = meniscus coverage, w = glint/caustic lighting
vec4 optical_bead(vec2 d, float r, float stretch_y) {
	float sag = mix(1.0 + stretch_y, 1.0 - stretch_y * 0.25,
			clamp(d.y / max(r, 0.001) * 0.5 + 0.5, 0.0, 1.0));
	vec2 dn = vec2(d.x, d.y / max(sag, 0.55));
	float dist = length(dn);
	if (dist >= r * 1.08) {
		return vec4(0.0);
	}
	float u = clamp(dist / max(r, 0.0001), 0.0, 1.0);
	float dome = sqrt(max(0.0, 1.0 - u * u));
	float inside = 1.0 - smoothstep(0.84, 1.0, u);
	// Strong convex spherical lens refraction inverting the scene through water dome.
	vec2 lens_dir = (-dn / max(r, 0.0001)) * (0.48 + 0.85 * dome) * inside;

	// Dark Fresnel meniscus border around the droplet perimeter.
	float rim_band = smoothstep(0.75, 0.93, u) * (1.0 - smoothstep(0.93, 1.06, u));
	vec2 n_dir = dn / max(dist, 0.0001);
	float arc_bias = 0.55 + 0.45 * clamp(dot(n_dir, vec2(0.32, 0.94)), -1.0, 1.0);
	float rim = rim_band * arc_bias;

	// Sharp upper-left sky specular glint + focused lower internal caustic glow.
	float glint = smoothstep(0.52, 0.76, u) * (1.0 - smoothstep(0.80, 0.94, u))
			* pow(clamp(dot(n_dir, vec2(-0.62, -0.78)), 0.0, 1.0), 5.0);
	float caustic = (1.0 - smoothstep(0.12, 0.60, length((dn / max(r, 0.0001)) - vec2(0.16, 0.36))))
			* inside * 0.50;
	float spec = clamp(glint * 1.1 + caustic * 0.45, 0.0, 1.0);
	return vec4(lens_dir, max(inside, rim), spec - rim * 0.90);
}

void rain_layer(vec2 uv_world, float scale, float slide, float seed, float exist_thresh,
		float r_min, float r_max, float is_hero, float angle,
		out vec2 out_lens, out float out_rim, out float out_spec, out float out_mask) {
	// Keep cell progression bounded with mod() so float precision never degrades.
	float bounded_slide = mod(slide, 256.0);
	vec2 p = rot2d(uv_world, angle) * scale;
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
	float r = mix(r_min, r_max, pow(rain_hash(mod(id, 128.0) + seed + 7.13), 1.45));
	float max_jit = max(0.04, 0.44 - r * 1.05);
	vec2 jrnd = vec2(
			rain_hash(mod(id, 128.0) * 1.9 + seed + 13.7),
			rain_hash(mod(id, 128.0) * 2.7 + seed + 29.1)) - 0.5;
	// Stick-slip horizontal micro-wobble on hero drops sliding down glass.
	float slip_step = bounded_slide + floor(sin(bounded_slide * 1.6 + rnd * 17.0) * 0.5 + 0.5) * 0.03;
	float wobble = is_hero * sin(slip_step * 2.1 + rnd * 19.0) * 0.05;
	vec2 d = f - jrnd * (max_jit * 2.0) - vec2(wobble, 0.0);

	vec4 b = optical_bead(d, r, is_hero * 0.25);
	vec2 lens = rot2d(b.xy, -angle);
	float rim = max(0.0, -b.w) * 1.2;
	float spec = max(0.0, b.w);
	float mask = smoothstep(r * 1.02, r * 0.68, length(vec2(d.x, d.y / (1.0 + is_hero * 0.16))));

	if (is_hero > 0.5) {
		// Trail of 4 shrinking micro-droplets in the wake behind each hero drop.
		for (int wi = 1; wi <= 4; wi++) {
			float wf = float(wi);
			float w_rad = r * clamp(0.40 - wf * 0.065, 0.14, 0.40);
			vec2 w_off = vec2(-wobble * (0.35 + wf * 0.18), r * (1.28 + wf * 0.72));
			vec2 wd = d - w_off;
			vec4 sat = optical_bead(wd, w_rad, 0.06);
			float fade = 1.0 - wf * 0.18;
			lens += rot2d(sat.xy, -angle) * 0.52 * fade;
			rim = max(rim, max(0.0, -sat.w) * fade);
			spec = max(spec, max(0.0, sat.w) * 0.65 * fade);
			mask = max(mask, smoothstep(w_rad * 1.04, w_rad * 0.5, length(wd)) * fade);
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
		COLOR = vec4(texture(screen_texture, uv).rgb, 1.0);
	} else {
		vec2 centered = (uv - 0.5) * vec2(aspect, 1.0);
		float len = length(centered);
		vec2 dir = flow_dir;
		if (dot(dir, dir) < 0.0001) {
			dir = vec2(0.0, 1.0);
		}
		dir = normalize(dir);
		vec2 side = vec2(-dir.y, dir.x);
		// Strictly bounded flow projection without infinite time stretching.
		vec2 flow_uv = vec2(dot(centered, side), dot(centered, dir));

		// Keep center reticle area clearer while real droplets frame the optics.
		float edge_bias = smoothstep(0.08, 0.58, len);
		float hero_thresh = mix(0.91, 0.80, edge_bias) - intensity * 0.06;
		float med_thresh = mix(0.87, 0.75, edge_bias) - intensity * 0.06;
		float mist_thresh = mix(0.84, 0.68, edge_bias) - intensity * 0.05;

		vec2 lens_a; float rim_a; float spec_a; float mask_a;
		vec2 lens_b; float rim_b; float spec_b; float mask_b;
		vec2 lens_c; float rim_c; float spec_c; float mask_c;

		float spd = clamp(speed_factor, 0.5, 2.5);
		// Layer 1: hero sliding drops with wake micro-drop chain
		rain_layer(flow_uv, 3.6, time_offset * (0.20 * spd), 11.3, hero_thresh, 0.14, 0.27, 1.0, 0.04,
				lens_a, rim_a, spec_a, mask_a);
		// Layer 2: mid & fine impact beads
		rain_layer(flow_uv + vec2(0.41, 0.17), 7.6, time_offset * (0.34 * spd), 47.7, med_thresh, 0.09, 0.17, 0.25, 0.28,
				lens_b, rim_b, spec_b, mask_b);
		// Layer 3: outer condensation micro-beads & mist
		rain_layer(flow_uv + vec2(0.19, 0.63), 15.2, time_offset * 0.08, 89.1, mist_thresh, 0.05, 0.11, 0.0, -0.22,
				lens_c, rim_c, spec_c, mask_c);

		vec2 refract_off = lens_a * 1.35 + lens_b * 0.85 + lens_c * 0.45;
		float drop_cov = clamp(max(mask_a, max(mask_b * 0.85, mask_c * 0.65)), 0.0, 1.0);
		vec2 screen_uv = clamp(uv + refract_off * refract_strength * intensity,
				vec2(0.001), vec2(0.999));

		vec3 col = texture(screen_texture, screen_uv).rgb;
		if (drop_cov > 0.05) {
			vec2 eps = vec2(0.0016 * intensity);
			vec3 soft_col = (
				col
				+ texture(screen_texture, clamp(screen_uv + vec2(eps.x, eps.y), vec2(0.001), vec2(0.999))).rgb
				+ texture(screen_texture, clamp(screen_uv - vec2(eps.x, eps.y), vec2(0.001), vec2(0.999))).rgb
			) / 3.0;
			col = mix(col, soft_col, drop_cov * 0.55);
		}
		// Subtle cool outer glass condensation ring outside center view
		float outer_mist = smoothstep(0.32, 0.68, len) * (1.0 - drop_cov) * 0.06 * intensity;
		col = mix(col, col * vec3(0.93, 0.96, 1.0) + vec3(0.02, 0.025, 0.03), outer_mist);

		float rim = max(rim_a, max(rim_b * 0.85, rim_c * 0.65));
		col *= (1.0 - clamp(rim * 0.28 * intensity, 0.0, 0.34));

		float spec = max(spec_a, max(spec_b * 0.78, spec_c * 0.48));
		float scene_luma = clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.18, 1.0);
		col *= (1.0 + spec * 0.28 * intensity);
		col += vec3(0.86, 0.93, 1.0) * (spec * spec * 0.18 * scene_luma * intensity);

		COLOR = vec4(col, 1.0);
	}
}
