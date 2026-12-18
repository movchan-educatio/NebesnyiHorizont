shader_type canvas_item;
render_mode unshaded;

// Lightweight 1-pass GoPro Hero 12 optics overlay for Apple Metal TBDR (< 0.3 ms).
// - Zero loops, zero extra textures in VRAM (0 MB VRAM).
// - Single texture sample inside the central 84% of the frame; outer 8% border
//   adds two radial samples for subtle lens chromatic aberration.
// - Dynamic sun lens flare + horizontal anamorphic glare, speed dive vignette,
//   and peripheral water droplets / explosion smoke dust on the front glass.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float aspect : hint_range(0.5, 3.0) = 2.1667;
uniform vec2 sun_uv = vec2(0.5, 0.25);
uniform float sun_flare_intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 sun_tint : source_color = vec3(1.0, 0.92, 0.78);

uniform float ca_strength : hint_range(0.0, 0.025) = 0.0052;
uniform float vignette_base : hint_range(0.0, 0.5) = 0.12;
uniform float vignette_dive : hint_range(0.0, 0.5) = 0.0;

uniform float water_droplets : hint_range(0.0, 1.0) = 0.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.0;
uniform float droplet_drift_x : hint_range(-0.35, 0.35) = 0.0;
uniform float droplet_slide = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec4 eval_bead_layer(vec2 uv_glass, float scale, float slide, float seed, float exist_thresh,
		float r_min, float r_max) {
	float bounded_slide = mod(slide, 256.0);
	vec2 p = uv_glass * scale;
	p.x += droplet_drift_x * scale * 0.14;
	p.y -= bounded_slide;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	vec2 cid = mod(id, 128.0);

	float rnd = hash21(cid + seed);
	if (rnd < exist_thresh) {
		return vec4(0.0);
	}
	float r = mix(r_min, r_max, pow(hash21(cid + seed + 7.13), 1.4));
	float max_jit = max(0.03, 0.42 - r);
	vec2 jrnd = vec2(
			hash21(cid * 1.9 + seed + 13.7),
			hash21(cid * 2.7 + seed + 29.1)) - 0.5;
	vec2 d = f - jrnd * (max_jit * 1.8);

	float dist = length(d);
	if (dist >= r) {
		return vec4(0.0);
	}
	float u = dist / max(r, 0.0001);
	float dome = sqrt(max(0.0, 1.0 - u * u));
	float inside = 1.0 - smoothstep(0.75, 1.0, u);
	vec2 lens_dir = (-d / max(r, 0.0001)) * (0.35 + 0.65 * dome) * inside;

	float rim = smoothstep(0.72, 0.92, u) * (1.0 - smoothstep(0.92, 1.0, u));
	vec2 n_dir = d / max(dist, 0.0001);
	float glint = smoothstep(0.45, 0.78, u) * (1.0 - smoothstep(0.80, 0.96, u))
			* pow(clamp(dot(n_dir, vec2(-0.56, -0.82)), 0.0, 1.0), 5.0);
	// Encode refract (xy), inside mask (z), signed meniscus/glint (w)
	return vec4(lens_dir, inside, glint * 0.75 - rim * 0.22);
}

float lens_ghost(vec2 uv, vec2 center, float radius, float asp) {
	vec2 d = (uv - center) * vec2(asp, 1.0);
	float r = length(d) / max(radius, 0.001);
	float disc = (1.0 - smoothstep(0.65, 1.05, r)) * 0.38;
	float ring = smoothstep(0.72, 0.92, r) * (1.0 - smoothstep(0.92, 1.06, r)) * 0.62;
	return disc + ring;
}

float dust_speck_layer(vec2 uv_glass, float scale, float seed, float exist_thresh, float r_max) {
	vec2 p = uv_glass * scale;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	vec2 cid = mod(id, 128.0);
	float rnd = hash21(cid + seed);
	if (rnd < exist_thresh) {
		return 0.0;
	}
	float r = mix(r_max * 0.45, r_max, hash21(cid + seed + 5.1));
	vec2 j = vec2(hash21(cid * 1.7 + seed + 11.3), hash21(cid * 2.3 + seed + 19.7)) - 0.5;
	float dist = length(f - j * (0.85 - r * 2.0));
	return (1.0 - smoothstep(r * 0.35, r, dist));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 glass_uv = (uv - 0.5) * vec2(aspect, 1.0);
	float glass_r = length(glass_uv);
	// Keep the central aiming cone clear; water and dust collect toward the outer lens.
	float periph = smoothstep(0.16, 0.56, glass_r);

	vec2 refract_off = vec2(0.0);
	float drop_rim = 0.0;
	float drop_spec = 0.0;
	float drop_cov = 0.0;

	if (water_droplets > 0.004) {
		float edge_thresh_a = mix(0.94, 0.78, periph) - water_droplets * 0.10;
		float edge_thresh_b = mix(0.92, 0.72, periph) - water_droplets * 0.10;
		vec4 la = eval_bead_layer(glass_uv, 5.4, droplet_slide * 0.55, 11.3, edge_thresh_a, 0.08, 0.155);
		vec4 lb = eval_bead_layer(glass_uv + vec2(0.37, 0.21), 10.6, droplet_slide * 0.30, 47.7, edge_thresh_b, 0.055, 0.11);
		refract_off = (la.xy * 0.95 + lb.xy * 0.55) * (0.35 + 0.65 * periph);
		drop_rim = max(max(0.0, -la.w), max(0.0, -lb.w) * 0.75);
		drop_spec = max(max(0.0, la.w), max(0.0, lb.w) * 0.70);
		drop_cov = clamp(max(la.z, lb.z * 0.8), 0.0, 1.0);
	}

	vec2 base_uv = clamp(uv + refract_off * (0.022 * water_droplets), vec2(0.001), vec2(0.999));
	vec3 col = textureLod(screen_texture, base_uv, 0.0).rgb;

	// Edge-only chromatic aberration (outer 8% border of the frame).
	vec2 norm_c = abs(uv - 0.5) * 2.0;
	float ca_mask = smoothstep(0.84, 1.0, max(norm_c.x, norm_c.y));
	if (ca_mask > 0.001 && ca_strength > 0.0001) {
		vec2 radial = uv - 0.5;
		float shift = ca_strength * ca_mask;
		col.r = textureLod(screen_texture, clamp(base_uv + radial * shift, vec2(0.001), vec2(0.999)), 0.0).r;
		col.b = textureLod(screen_texture, clamp(base_uv - radial * shift, vec2(0.001), vec2(0.999)), 0.0).b;
	}

	if (water_droplets > 0.004) {
		col *= 1.0 - clamp(drop_rim * 0.24 * water_droplets, 0.0, 0.11);
		float sun_boost = 1.0 + sun_flare_intensity * 0.85;
		vec3 spec_col = mix(vec3(0.86, 0.93, 1.0), sun_tint, 0.40);
		col += spec_col * (drop_spec * 0.28 * water_droplets * sun_boost) * drop_cov;
	}

	// Brief dust / explosion smoke particulates & peripheral haze on the lens.
	if (dust_amount > 0.004) {
		float dust_edge = smoothstep(0.10, 0.72, glass_r);
		float sp_a = dust_speck_layer(glass_uv + vec2(droplet_drift_x * 0.2, 0.0), 4.6, 31.7, 0.76 - dust_amount * 0.12, 0.19);
		float sp_b = dust_speck_layer(glass_uv + vec2(0.19, 0.41), 9.8, 73.1, 0.74 - dust_amount * 0.12, 0.13);
		float specks = clamp(sp_a * 0.65 + sp_b * 0.45, 0.0, 1.0) * dust_edge;
		vec3 dust_col = mix(vec3(0.42, 0.37, 0.31), sun_tint * 0.72, clamp(sun_flare_intensity * 0.55, 0.0, 0.75));
		col = mix(col, dust_col, clamp((dust_edge * 0.24 + specks * 0.28) * dust_amount, 0.0, 0.48));
	}

	// Dynamic Sun Lens Flare + Anamorphic Glare (occluded via geometry raycast in FPVCamera.gd).
	if (sun_flare_intensity > 0.002) {
		vec2 sd = (uv - sun_uv) * vec2(aspect, 1.0);
		float d2 = dot(sd, sd);
		vec3 glow_core = sun_tint * (exp(-d2 * 95.0) * 0.34 + 0.0036 / (d2 + 0.016)) * 0.54;

		float anam_wide = exp(-abs(sd.y) * 46.0) * exp(-abs(sd.x) * 2.8);
		float anam_core = exp(-abs(sd.y) * 155.0) * exp(-abs(sd.x) * 1.95);
		vec3 anam_col = mix(vec3(0.42, 0.76, 1.0), sun_tint, 0.32) * (anam_wide * 0.22 + anam_core * 0.42);

		vec2 axis = vec2(0.5) - sun_uv;
		float g1 = lens_ghost(uv, sun_uv + axis * 0.52, 0.062, aspect);
		float g2 = lens_ghost(uv, sun_uv + axis * 1.15, 0.092, aspect);
		float g3 = lens_ghost(uv, sun_uv + axis * 1.58, 0.044, aspect);
		vec3 ghosts = vec3(0.32, 0.84, 0.96) * (g1 * 0.14)
				+ vec3(1.00, 0.68, 0.28) * (g2 * 0.12)
				+ vec3(0.54, 0.56, 1.00) * (g3 * 0.10);

		vec3 flare = (glow_core + anam_col + ghosts) * sun_flare_intensity;
		col += flare * (1.0 - clamp(col, 0.0, 1.0) * 0.42);
	}

	// Dynamic GoPro speed vignette during dives.
	vec2 vd = (uv - 0.5) * vec2(1.0, 0.90);
	float v_start = mix(0.34, 0.18, clamp(vignette_dive * 2.5, 0.0, 1.0));
	float v = smoothstep(v_start, 0.84, length(vd));
	v = v * v * (3.0 - 2.0 * v);
	col *= 1.0 - v * clamp(vignette_base + vignette_dive, 0.0, 0.52);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
