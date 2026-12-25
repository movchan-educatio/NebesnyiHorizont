shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Dedicated Translucent Polycarbonate PBR Shader for propellers & prop guards.
// Separate pipeline from opaque surfaces so solid chassis parts keep full opaque depth
// pre-pass with zero sorting glitches, while translucent blades exhibit realistic Fresnel
// edge thickness, crisp studio clearcoat reflections, and clean LOWSPEC performance.

uniform vec3 base_color : source_color = vec3(0.0, 0.898, 1.0);
uniform vec3 secondary_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float opacity_val : hint_range(0.18, 0.96) = 0.54;
uniform float roughness_val : hint_range(0.04, 0.95) = 0.18;
uniform float specular_val : hint_range(0.0, 1.0) = 0.68;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.80;
uniform float clearcoat_rough_val : hint_range(0.02, 0.8) = 0.07;
uniform int quality_tier : hint_range(0, 2) = 1;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.4);

	// Real polycarbonate stays clear in the thin center and deepens at grazing edges
	vec3 center_col = mix(base_color, base_color * 1.15, 0.35);
	vec3 edge_col = mix(center_col, base_color * 1.35 + vec3(0.08), fresnel * 0.65);
	float alpha = clamp(opacity_val * 0.84 + fresnel * (1.0 - opacity_val * 0.55) * 0.68, 0.18, 0.94);

	ALBEDO = clamp(edge_col, vec3(0.0), vec3(1.0));
	METALLIC = 0.02;
	ROUGHNESS = clamp(roughness_val, 0.06, 0.90);
	SPECULAR = specular_val;
	// LOW tier omits dual-lobe clearcoat BRDF on translucent overdraw for mobile fill-rate
	CLEARCOAT = quality_tier == 0 ? 0.0 : clearcoat_val;
	CLEARCOAT_ROUGHNESS = clearcoat_rough_val;
	ALPHA = alpha;
	EMISSION = vec3(0.0);
}
