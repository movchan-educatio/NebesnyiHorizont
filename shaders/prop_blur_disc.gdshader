shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Translucent motion-blur propeller disc with world-space anisotropic bow-tie sun glint.
// Designed for iOS Metal (< 0.04 ms per disc): zero texture fetches, zero screen reads.

uniform vec4 prop_color : source_color = vec4(0.18, 0.20, 0.22, 1.0);
uniform vec4 tip_color : source_color = vec4(0.78, 0.80, 0.78, 1.0);
uniform vec3 sun_dir = vec3(0.45, 0.72, 0.52);
uniform vec3 sun_color = vec3(1.0, 0.95, 0.86);
uniform float rpm_norm : hint_range(0.0, 1.0) = 0.0;
uniform float spin_phase : hint_range(0.0, 62.8318) = 0.0;
uniform float blade_count : hint_range(2.0, 5.0) = 3.0;
uniform float base_alpha : hint_range(0.0, 0.8) = 0.36;
uniform bool fpv_sweep = false;
uniform float chipped : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_world_radial;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_radial = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 0.99 || r < 0.14) {
		discard;
	}

	float ang = atan(p.y, p.x);
	float max_r = 1.0;
	if (chipped > 0.5) {
		max_r = 0.85 + 0.12 * sin(ang + spin_phase * 0.5);
	}
	float rn = r / max_r;
	if (rn > 0.99) {
		discard;
	}

	float inner_fade = smoothstep(0.14, 0.28, r);
	float outer_fade = 1.0 - smoothstep(0.88, 0.99, rn);
	float radial_env = inner_fade * outer_fade;

	// Shutter-strobe blade lobes smooth out into a continuous disc as RPM rises.
	float lobe = 0.5 + 0.5 * cos(ang * blade_count + spin_phase);
	float disc_alpha;
	if (fpv_sweep) {
		// The plane turns with the motor. Keep soft blade trails at flight speed.
		float trail = lobe * lobe;
		disc_alpha = radial_env * mix(0.15 + 1.65 * trail, 0.52 + 0.48 * trail, rpm_norm);
	} else {
		float strobe_contrast = mix(0.62, 0.14, rpm_norm);
		float chord_band = 0.86 + 0.14 * sin(r * 26.0);
		float sweep_fill = mix(0.58, 0.92, rpm_norm);
		disc_alpha = radial_env * mix(sweep_fill, lobe, strobe_contrast) * chord_band;
	}

	// Subtle tip accent band near outer blade arc.
	float tip_band = smoothstep(0.76, 0.90, rn) * (1.0 - smoothstep(0.92, 0.99, rn));
	vec3 body_col = mix(prop_color.rgb, tip_color.rgb, tip_band * 0.58);

	// World-space anisotropic bow-tie sun glint across spinning brushed blades.
	vec3 r_world = normalize(v_world_radial);
	vec3 n_world = normalize(v_world_normal);
	vec3 v_world = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 l_world = normalize(sun_dir);
	vec3 h_world = normalize(l_world + v_world);

	float h_dot_r = abs(dot(h_world, r_world));
	float sun_facing = 0.25 + 0.75 * abs(dot(n_world, l_world));
	float outer_glint = smoothstep(0.25, 0.85, rn);
	float aniso = pow(clamp(1.0 - h_dot_r, 0.0001, 1.0), 10.0) * sun_facing * outer_glint * outer_fade;
	if (fpv_sweep) {
		aniso *= 0.48;
	}
	float grazing = pow(max(1.0 - abs(dot(n_world, v_world)), 0.0001), 2.2) * 0.35 * radial_env;

	// Sunlit ambient lift + HDR glint peak (gently triggers 1.1 selective AgX bloom).
	vec3 lit_col = body_col * (0.72 + 0.42 * sun_facing)
			+ sun_color * (aniso * 2.2 * rpm_norm + grazing * 0.28 * rpm_norm);

	ALBEDO = lit_col;
	// Reverse Z reaches 1 at the near plane. Fade only the pixels crossing
	// it, preserving the measured rotor radius everywhere else.
	float near_fade = fpv_sweep ? 1.0 - smoothstep(0.7, 1.0, FRAGCOORD.z) : 1.0;
	ALPHA = clamp((disc_alpha * base_alpha + aniso * 0.42 * rpm_norm) * near_fade, 0.0, 0.82);
}
