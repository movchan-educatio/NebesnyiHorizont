shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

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

	// Subtle precision studio reference ring on the turntable floor
	float ring_dist = abs(radial - ring_radius);
	float ring_line = (1.0 - smoothstep(0.002, 0.009, ring_dist)) * ring_opacity * edge_fade;

	// Subtle directional ticks at 90-degree intervals
	float angle = atan(p.x, p.y);
	float cross_mask = smoothstep(0.996, 0.9995, abs(cos(angle * 2.0)));
	float tick_band = smoothstep(ring_radius - 0.045, ring_radius - 0.04, radial)
		* (1.0 - smoothstep(ring_radius + 0.04, ring_radius + 0.045, radial));
	float tick_line = cross_mask * tick_band * ring_opacity * 0.75 * edge_fade;

	vec3 col = mix(floor_color, shadow_color, shadow_mask);
	col += ring_color * (ring_line + tick_line);

	// Slight floor brightening near center to emulate studio bounce on Medium/High
	float bounce = (1.0 - smoothstep(0.0, floor_radius * 0.65, radial)) * sheen_strength * (1.0 - shadow_mask * 0.8);
	col += vec3(bounce);

	ALBEDO = col;
	ROUGHNESS = clamp(floor_roughness + shadow_mask * 0.20, 0.45, 0.98);
	METALLIC = floor_metallic * (1.0 - shadow_mask);
	SPECULAR = mix(0.16, 0.04, shadow_mask);
	ALPHA = clamp(edge_fade * (0.76 + shadow_mask * 0.24), 0.0, 1.0);
}
