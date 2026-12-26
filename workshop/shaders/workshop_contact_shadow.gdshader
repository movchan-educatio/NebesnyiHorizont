shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Studio cyclorama floor with soft elliptical contact shadow under the drone
// and optional subtle floor sheen on Medium/High quality tiers.

uniform vec3 floor_color : source_color = vec3(0.115, 0.132, 0.156);
uniform vec3 shadow_color : source_color = vec3(0.018, 0.022, 0.028);
uniform vec2 shadow_radii = vec2(0.42, 0.42);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.72;
uniform float shadow_softness : hint_range(0.1, 2.5) = 0.95;
uniform float floor_radius : hint_range(0.5, 6.0) = 2.6;
uniform float floor_roughness : hint_range(0.08, 1.0) = 0.58;
uniform float floor_metallic : hint_range(0.0, 0.6) = 0.06;
uniform float ring_opacity : hint_range(0.0, 0.5) = 0.14;
uniform vec3 ring_color : source_color = vec3(0.21, 0.85, 1.0);
uniform float ring_radius : hint_range(0.15, 2.0) = 0.66;
uniform float sheen_strength : hint_range(0.0, 0.4) = 0.08;
uniform int floor_pattern_mode : hint_range(0, 5) = 0; // 0=Studio, 1=Garage, 2=RacingPit, 3=Industrial, 4=CyberLab, 5=OutdoorTable
uniform vec3 pattern_accent : source_color = vec3(0.21, 0.85, 1.0);
uniform float pattern_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos.xz;
	float radial = length(p);

	// Seamless fade into the studio backdrop so no hard horizon line appears
	float edge_fade = 1.0 - smoothstep(floor_radius * 0.38, floor_radius, radial);

	// Dual-layer contact shadow: tight core directly beneath chassis + broad soft penumbra
	vec2 norm_p = p / max(shadow_radii, vec2(0.05));
	float d_ell = length(norm_p);
	float core_shadow = exp(-d_ell * d_ell * (2.6 / max(shadow_softness, 0.25)));
	float wide_shadow = exp(-d_ell * d_ell * (0.68 / max(shadow_softness, 0.25)));
	float shadow_mask = clamp(core_shadow * 0.68 + wide_shadow * 0.45, 0.0, 1.0) * shadow_strength;

	vec3 base_floor = floor_color;
	float extra_rough = 0.0;
	vec3 pattern_glow = vec3(0.0);

	// Procedural LOWSPEC-safe floor styling for all 6 Workshop Environment styles
	if (floor_pattern_mode == 1) {
		// Home Garage: subtle wooden workbench planks + silicone soldering mat in center
		float plank = sin(p.y * 26.0 + sin(p.x * 5.0) * 0.8) * 0.5 + 0.5;
		float grain = sin(p.x * 54.0 + plank * 3.2) * 0.035;
		float seam = 1.0 - smoothstep(0.0, 0.012, abs(fract(p.y * 3.6) - 0.5));
		base_floor = base_floor * (0.92 + grain) - vec3(seam * 0.035);
		// Central ESD workbench cutting mat with subtle 10cm calibration grid
		vec2 mat_d = abs(p) - vec2(ring_radius * 1.15, ring_radius * 0.86);
		float in_mat = 1.0 - smoothstep(-0.01, 0.01, max(mat_d.x, mat_d.y));
		float mat_border = (1.0 - smoothstep(0.004, 0.016, abs(max(mat_d.x, mat_d.y)))) * in_mat;
		vec2 g = abs(fract(p * 10.0) - 0.5);
		float grid_l = (1.0 - smoothstep(0.015, 0.045, min(g.x, g.y))) * in_mat * 0.14;
		base_floor = mix(base_floor, vec3(0.065, 0.125, 0.115), in_mat * 0.72 * pattern_strength);
		pattern_glow += pattern_accent * (grid_l + mat_border * 0.28) * pattern_strength * edge_fade;
		extra_rough = in_mat * 0.12;
	} else if (floor_pattern_mode == 2) {
		// Racing Pit: carbon-tarmac pit bay with motorsport checkered curb & chevron lines
		float micro = fract(sin(dot(floor(p * 42.0), vec2(12.9898, 78.233))) * 43758.5453);
		base_floor *= (0.94 + micro * 0.08);
		float curb_band = smoothstep(ring_radius * 1.08, ring_radius * 1.10, radial)
			* (1.0 - smoothstep(ring_radius * 1.22, ring_radius * 1.24, radial));
		float seg = floor((atan(p.x, p.y) + 3.1415926) * 8.0 / 3.1415926);
		float chk = mod(seg, 2.0);
		vec3 curb_col = mix(vec3(0.88, 0.90, 0.92), pattern_accent, chk);
		base_floor = mix(base_floor, curb_col * 0.55, curb_band * 0.58 * pattern_strength * edge_fade);
		float pit_line = (1.0 - smoothstep(0.003, 0.012, abs(abs(p.x) - ring_radius * 0.92))) * 0.26;
		pattern_glow += pattern_accent * pit_line * pattern_strength * edge_fade;
	} else if (floor_pattern_mode == 3) {
		// Industrial Workshop: modular steel/concrete floor tiles + perimeter caution stripes
		vec2 tile = abs(fract(p * 1.8) - 0.5);
		float seam = 1.0 - smoothstep(0.008, 0.022, min(tile.x, tile.y));
		base_floor = mix(base_floor, base_floor * 0.62, seam * 0.65 * pattern_strength);
		float haz_band = smoothstep(ring_radius * 1.14, ring_radius * 1.16, radial)
			* (1.0 - smoothstep(ring_radius * 1.24, ring_radius * 1.26, radial));
		float stripe = step(0.5, fract((p.x + p.y) * 9.0));
		vec3 haz_col = mix(vec3(0.08, 0.085, 0.09), pattern_accent * 0.72, stripe);
		base_floor = mix(base_floor, haz_col, haz_band * 0.65 * pattern_strength * edge_fade);
	} else if (floor_pattern_mode == 4) {
		// Cyber Lab: clean obsidian telemetry floor with precision grid & dual scan rings
		vec2 cg = abs(fract(p * 6.0) - 0.5);
		float grid_fine = (1.0 - smoothstep(0.008, 0.028, min(cg.x, cg.y))) * 0.16;
		float r1 = 1.0 - smoothstep(0.003, 0.011, abs(radial - ring_radius * 0.76));
		float r2 = 1.0 - smoothstep(0.002, 0.009, abs(radial - ring_radius * 1.24));
		pattern_glow += pattern_accent * (grid_fine + r1 * 0.34 + r2 * 0.22) * pattern_strength * edge_fade;
	} else if (floor_pattern_mode == 5) {
		// Outdoor Table: natural weathered wooden field pit table
		float board = sin(p.x * 16.0) * 0.04 + sin(p.y * 48.0 + p.x * 4.0) * 0.025;
		float joint = 1.0 - smoothstep(0.0, 0.014, abs(fract(p.x * 2.8) - 0.5));
		base_floor = base_floor * (0.94 + board) - vec3(joint * 0.045 * pattern_strength);
		extra_rough = 0.16;
	}

	// Subtle precision studio reference ring on the turntable floor
	float ring_dist = abs(radial - ring_radius);
	float ring_line = (1.0 - smoothstep(0.001, 0.003 + fwidth(radial), ring_dist)) * ring_opacity * edge_fade;

	// Subtle directional ticks at 90-degree intervals
	float angle = atan(p.x, p.y);
	float cross_mask = smoothstep(0.996, 0.9995, abs(cos(angle * 2.0)));
	float tick_band = smoothstep(ring_radius - 0.045, ring_radius - 0.04, radial)
		* (1.0 - smoothstep(ring_radius + 0.04, ring_radius + 0.045, radial));
	float tick_line = cross_mask * tick_band * ring_opacity * 0.75 * edge_fade;

	if (floor_pattern_mode == 0 && ring_opacity > 0.0) {
		base_floor *= 1.0 - 0.74*smoothstep(ring_radius+0.018, ring_radius+0.026, radial);
		tick_line = 0.0;
	}
	vec3 col = mix(base_floor, shadow_color, shadow_mask);
	col += ring_color * (ring_line + tick_line) + pattern_glow * (1.0 - shadow_mask * 0.72);

	// Slight floor brightening near center to emulate studio bounce on Medium/High
	float bounce = (1.0 - smoothstep(0.0, floor_radius * 0.65, radial)) * sheen_strength * (1.0 - shadow_mask * 0.8);
	col += vec3(bounce*(1.0-shadow_mask));

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(floor_roughness + extra_rough + shadow_mask * 0.20, 0.42, 0.98);
	METALLIC = floor_metallic * (1.0 - shadow_mask);
	SPECULAR = mix(0.16, 0.04, shadow_mask);
	ALPHA = clamp(edge_fade * (0.95 + shadow_mask * 0.05), 0.0, 1.0);
}
