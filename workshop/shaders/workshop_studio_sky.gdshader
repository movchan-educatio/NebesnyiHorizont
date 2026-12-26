shader_type sky;

// Studio IBL sky shader for Drone Workshop:
// Renders softboxes and rim reflection panels for realistic PBR metal/carbon/clearcoat
// response across both Forward+ and Mobile renderers, plus a smooth studio gradient.

uniform vec3 top_color : source_color = vec3(0.085, 0.100, 0.125);
uniform vec3 horizon_color : source_color = vec3(0.145, 0.168, 0.200);
uniform vec3 bottom_color : source_color = vec3(0.055, 0.064, 0.078);

uniform vec3 key_panel_dir = vec3(0.50, 0.72, 0.48);
uniform vec3 key_panel_color : source_color = vec3(1.0, 0.98, 0.95);
uniform float key_panel_intensity : hint_range(0.0, 8.0) = 2.6;
uniform float key_panel_size : hint_range(0.05, 0.9) = 0.34;

uniform vec3 fill_panel_dir = vec3(-0.68, 0.36, 0.63);
uniform vec3 fill_panel_color : source_color = vec3(0.84, 0.91, 1.0);
uniform float fill_panel_intensity : hint_range(0.0, 6.0) = 1.25;
uniform float fill_panel_size : hint_range(0.05, 0.9) = 0.44;

uniform vec3 rim_panel_dir = vec3(-0.34, 0.34, -0.88);
uniform vec3 rim_panel_color : source_color = vec3(0.90, 0.96, 1.0);
uniform float rim_panel_intensity : hint_range(0.0, 8.0) = 2.2;
uniform float rim_panel_size : hint_range(0.04, 0.8) = 0.28;

uniform vec3 overhead_strip_color : source_color = vec3(0.96, 0.98, 1.0);
uniform float overhead_strip_intensity : hint_range(0.0, 6.0) = 1.45;
uniform float background_panel_mix : hint_range(0.0, 1.0) = 0.12;

float softbox_mask(vec3 dir, vec3 panel_dir, float radius) {
	vec3 pdir = normalize(panel_dir);
	float nd = dot(dir, pdir);
	vec3 right = normalize(cross(pdir,vec3(0.0,1.0,0.0)));
	vec2 q = abs(vec2(dot(dir,right),dot(dir,cross(right,pdir))));
	vec2 box = q / (max(nd,0.001)*radius*vec2(2.7,0.62));
	return 1.0-smoothstep(0.76,1.14,max(box.x,box.y));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;

	// Smooth vertical studio cyclorama gradient
	vec3 grad;
	if (y >= 0.0) {
		float t = pow(clamp(y, 0.0, 1.0), 0.68);
		grad = mix(horizon_color, top_color, t);
	} else {
		float t = pow(clamp(-y, 0.0, 1.0), 0.55);
		grad = mix(horizon_color, bottom_color, t);
	}

	// Softbox panels (full strength for radiance/reflections, subtle in direct background)
	float key_m = softbox_mask(d, key_panel_dir, key_panel_size);
	float fill_m = softbox_mask(d, fill_panel_dir, fill_panel_size);
	float rim_m = softbox_mask(d, rim_panel_dir, rim_panel_size);

	// Overhead automotive-style light strip for sleek specular sweep on frames & curved shells
	float strip_y = smoothstep(0.62, 0.93, y);
	float strip_x = 1.0 - smoothstep(0.14, 0.34, abs(d.x));
	float strip_m = strip_y * strip_x;

	vec3 panels = key_panel_color * (key_m * key_panel_intensity)
		+ fill_panel_color * (fill_m * fill_panel_intensity)
		+ rim_panel_color * (rim_m * rim_panel_intensity)
		+ overhead_strip_color * (strip_m * overhead_strip_intensity);

	// AT_CUBEMAP_PASS is true when baking IBL reflections & irradiance;
	// keep direct camera sky clean and distraction-free so the drone pops.
	if (AT_CUBEMAP_PASS) {
		float side = smoothstep(0.86,0.95,abs(d.x))*(1.0-smoothstep(0.07,0.14,abs(d.z+0.23)));
		COLOR = grad + panels + side*rim_panel_color*rim_panel_intensity;
	} else {
		// Smooth neutral cyclorama horizon glow without distracting bright circles
		float horizon_band = exp(-pow((y - 0.02) * 3.4, 2.0));
		vec3 studio_glow = mix(horizon_color, key_panel_color, 0.08) * (horizon_band * 0.14);
		COLOR = grad + studio_glow + panels * (background_panel_mix * 0.15);
	}
}
