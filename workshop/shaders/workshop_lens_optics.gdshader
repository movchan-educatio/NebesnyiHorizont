shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Authentic dark optical FPV lens glass with subtle multi-coated cyan/violet AR glint.
// Applied exclusively to `protected_lens` meshes so camera optics NEVER get painted.

uniform vec3 glass_base : source_color = vec3(0.018, 0.024, 0.042);
uniform vec3 ar_coating_a : source_color = vec3(0.10, 0.58, 0.92);
uniform vec3 ar_coating_b : source_color = vec3(0.46, 0.18, 0.78);

uniform vec3 lens_center;
uniform bool studio_optics = false;
uniform vec3 lens_half = vec3(1.0);
varying vec3 lens_p;

void vertex() {
	lens_p = (VERTEX - lens_center)/lens_half;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.6);

	vec3 ar_tint = mix(ar_coating_a, ar_coating_b, smoothstep(0.15, 0.85, fresnel));
	vec3 col = glass_base + ar_tint * (fresnel * 0.34);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = 0.04;
	SPECULAR = 0.92;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
	vec2 disc = lens_half.z <= min(lens_half.x,lens_half.y) ? lens_p.xy :
		(lens_half.y < lens_half.x ? lens_p.xz : lens_p.zy);
	float r = length(disc);
	float ring = 1.0-smoothstep(0.01,0.08,abs(r-0.71));
	float light = 1.0-smoothstep(0.035,0.16,length(disc-vec2(0.24,0.29)));
	EMISSION = vec3(0.05,0.095,0.14)*ring + vec3(0.58,0.85,1.0)*light
		+ vec3(0.007,0.027,0.055)*smoothstep(0.22,0.62,r);
	if (studio_optics) {
		float iris = smoothstep(.35,.51,r)*(1.-smoothstep(.65,.97,r));
		float rings = pow(.5+.5*cos(69.*r),6.);
		float flare = exp(-27.*length((disc-vec2(.29,.36))*vec2(.54,1.)));
		ALBEDO = vec3(.001,.003,.005)+vec3(.008,.029,.026)*iris;
		SPECULAR = .32;
		CLEARCOAT = .47;
		EMISSION = vec3(.019,.036,.042)*iris*(.45+.31*rings)
			+ vec3(.033,.012,.055)*fresnel + vec3(.34,.51,.57)*flare
			+ vec3(.15,.064,.2)*exp(-17.*length(disc+vec2(.24,.23)));
	}
}
