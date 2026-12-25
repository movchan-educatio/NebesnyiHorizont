shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Authentic dark optical FPV lens glass with subtle multi-coated cyan/violet AR glint.
// Applied exclusively to `protected_lens` meshes so camera optics NEVER get painted.

uniform vec3 glass_base : source_color = vec3(0.018, 0.024, 0.042);
uniform vec3 ar_coating_a : source_color = vec3(0.10, 0.58, 0.92);
uniform vec3 ar_coating_b : source_color = vec3(0.46, 0.18, 0.78);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.6);

	vec3 ar_tint = mix(ar_coating_a, ar_coating_b, smoothstep(0.15, 0.85, fresnel));
	vec3 col = glass_base + ar_tint * (fresnel * 0.34);

	ALBEDO = col;
	METALLIC = 0.18;
	ROUGHNESS = 0.04;
	SPECULAR = 0.92;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
	EMISSION = vec3(0.0);
}
