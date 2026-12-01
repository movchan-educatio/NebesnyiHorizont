shader_type canvas_item;
render_mode unshaded;

// Mobile-safe natural rain on the FPV lens.
// Single screen_texture fetch outside drops; inside clear water beads, spherical
// optical dome refraction warps/inverts the background with a thin dark Fresnel
// meniscus rim and a tiny luminance-modulated sky glint (no milky white bubbles).

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float speed_factor : hint_range(0.0, 2.5) = 1.0;
uniform vec2 flow_dir = vec2(0.0, 1.0);
uniform float aspect = 1.7778;
uniform float time_offset = 0.0;
uniform float refract_strength : hint_range(0.0, 0.06) = 0.036;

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

// Returns vec4(refract_offset.xy, mask_and_rim, caustic_and_spec) for one bead.
vec4 optical_bead(vec2 d, float r, float stretch_y) {
	// Slight natural gravity sag at top, rounder bottom belly.
	float sag = mix(1.0 + stretch_y, 1.0 - stretch_y * 0.25, clamp(d.y / max(r, 0.001) * 0.5 + 0.5, 0.0, 1.0));
	vec2 dn = vec2(d.x, d.y / max(sag, 0.55));
	float dist = length(dn);
	if (dist >= r * 1.08) {
		return vec4(0.0);
	}
	float u = clamp(dist / max(r, 0.0001), 0.0, 1.0);
	float dome = sqrt(max(0.0, 1.0 - u * u));
	float inside = 1.0 - smoothstep(0.86, 1.0, u);
	// Convex lens inversion: samples opposite/magnified background through water sphere.
	vec2 lens_dir = (-dn / max(r, 0.0001)) * (0.45 + 0.75 * dome) * inside;

	// Crisp thin Fresnel rim around meniscus (stronger on bottom/side shadow arc).
	float rim_band = smoothstep(0.76, 0.94, u) * (1.0 - smoothstep(0.94, 1.06, u));
	vec2 n_dir = dn / max(dist, 0.0001);
	float arc_bias = 0.55 + 0.45 * clamp(dot(n_dir, vec2(0.32, 0.94)), -1.0, 1.0);
	float rim = rim_band * arc_bias;

	// Tiny sharp top-left glint + very subtle lower internal light focus (never white halo).
	float glint = smoothstep(0.55, 0.78, u) * (1.0 - smoothstep(0.82, 0.95, u))
			* pow(clamp(dot(n_dir, vec2(-0.62, -0.78)), 0.0, 1.0), 5.0);
	float caustic = (1.0 - smoothstep(0.15, 0.62, length((dn / max(r, 0.0001)) - vec2(0.18, 0.34))))
			* inside * 0.42;
	float spec = clamp(glint * 0.9 + caustic * 0.35, 0.0, 1.0);
	return vec4(lens_dir, max(inside, rim), spec - rim * 0.85);
}

// Organic cell layer with rotation + wake trail on hero drops.
// out_lens = refract offset, out_rim_shade = signed lighting (-rim darken, +spec), out_mask = inside coverage
void rain_layer(vec2 uv_world, float scale, float slide, float seed, float exist_thresh,
		float r_min, float r_max, float is_hero, float angle,
		out vec2 out_lens, out float out_rim, out float out_spec, out float out_mask) {
	vec2 p = rot2d(uv_world, angle) * scale;
	p.y -= slide;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;

	out_lens = vec2(0.0);
	out_rim = 0.0;
	out_spec = 0.0;
	out_mask = 0.0;

	// Search 3x3 only implicitly via clamped cell bounds? Keep single-cell zero-loop Mobile budget!
	// Clamp jitter so beads stay safely inside their own cell with zero seam clipping.
	float rnd = rain_hash(id + seed);
	if (rnd < exist_thresh) {
		return;
	}
	float r = mix(r_min, r_max, pow(rain_hash(id + seed + 7.13), 1.6));
	float max_jit = max(0.05, 0.46 - r * 1.15);
	vec2 jrnd = vec2(rain_hash(id * 1.9 + seed + 13.7), rain_hash(id * 2.7 + seed + 29.1)) - 0.5;
	// Subtle horizontal stick-slip wobble as larger droplets slide down glass.
	float wobble = is_hero * sin(slide * 1.8 + rnd * 19.0) * 0.045;
	vec2 d = f - jrnd * (max_jit * 2.0) - vec2(wobble, 0.0);

	vec4 b = optical_bead(d, r, is_hero * 0.22);
	vec2 lens = rot2d(b.xy, -angle);
	float rim = max(0.0, -b.w) * 1.15;
	float spec = max(0.0, b.w);
	float mask = smoothstep(r * 1.02, r * 0.70, length(vec2(d.x, d.y / (1.0 + is_hero * 0.14))));

	if (is_hero > 0.5) {
		// Micro satellite wake droplet trailing directly behind hero drop.
		vec2 wake_d = d - vec2(-wobble * 0.6, r * 1.38);
		vec4 sat = optical_bead(wake_d, r * 0.36, 0.05);
		lens += rot2d(sat.xy, -angle) * 0.55;
		rim = max(rim, max(0.0, -sat.w));
		spec = max(spec, max(0.0, sat.w) * 0.6);
		mask = max(mask, smoothstep(r * 0.38, r * 0.22, length(wake_d)));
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
		vec2 flow_uv = vec2(dot(centered, side), dot(centered, dir));

		// Airspeed adds a gentle outward slipstream on top of gravity.
		vec2 outward = centered / max(len, 0.001);
		flow_uv -= outward * time_offset * 0.012 * clamp(speed_factor, 0.0, 2.5);

		// Keep center crosshair cleaner while letting real droplets frame the optics naturally.
		float edge_bias = smoothstep(0.06, 0.55, len);
		float hero_thresh = mix(0.92, 0.84, edge_bias);
		float med_thresh = mix(0.89, 0.80, edge_bias);
		float micro_thresh = mix(0.85, 0.76, edge_bias);

		vec2 lens_a; float rim_a; float spec_a; float mask_a;
		vec2 lens_b; float rim_b; float spec_b; float mask_b;
		vec2 lens_c; float rim_c; float spec_c; float mask_c;

		rain_layer(flow_uv, 3.8, time_offset * 0.22, 11.3, hero_thresh, 0.13, 0.25, 1.0, 0.04,
				lens_a, rim_a, spec_a, mask_a);
		rain_layer(flow_uv + vec2(0.41, 0.17), 7.4, time_offset * 0.36, 47.7, med_thresh, 0.09, 0.17, 0.35, 0.31,
				lens_b, rim_b, spec_b, mask_b);
		rain_layer(flow_uv + vec2(0.19, 0.63), 13.8, time_offset * 0.11, 89.1, micro_thresh, 0.06, 0.12, 0.0, -0.24,
				lens_c, rim_c, spec_c, mask_c);

		vec2 refract_off = lens_a * 1.25 + lens_b * 0.82 + lens_c * 0.45;
		float drop_cov = clamp(max(mask_a, max(mask_b * 0.85, mask_c * 0.65)), 0.0, 1.0);
		vec2 screen_uv = clamp(uv + refract_off * refract_strength * intensity,
				vec2(0.001), vec2(0.999));

		vec3 col = texture(screen_texture, screen_uv).rgb;
		if (drop_cov > 0.05) {
			// Soft optical blur inside clear water beads (sampled only inside droplets).
			vec2 eps = vec2(0.0022 * intensity);
			vec3 soft_col = (
				col
				+ texture(screen_texture, clamp(screen_uv + vec2(eps.x, eps.y), vec2(0.001), vec2(0.999))).rgb
				+ texture(screen_texture, clamp(screen_uv - vec2(eps.x, eps.y), vec2(0.001), vec2(0.999))).rgb
			) / 3.0;
			col = mix(col, soft_col, drop_cov * 0.65);
		}

		// Natural physical shading: subtle dark Fresnel edge + scene-modulated caustic/glint.
		float rim = max(rim_a, max(rim_b * 0.85, rim_c * 0.65));
		col *= (1.0 - clamp(rim * 0.24 * intensity, 0.0, 0.28));

		float spec = max(spec_a, max(spec_b * 0.75, spec_c * 0.45));
		float scene_luma = clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.18, 1.0);
		// Caustic boosts brightness of what is behind the drop + small crisp sky pinpoint.
		col *= (1.0 + spec * 0.24 * intensity);
		col += vec3(0.85, 0.92, 0.98) * (spec * spec * 0.14 * scene_luma * intensity);

		COLOR = vec4(col, 1.0);
	}
}
