shader_type spatial;
render_mode unshaded, cull_back;

// Phase 2.5 Oil Rig batched beacon & floodlight lens dome (iOS Metal).
// Driven per-instance via MultiMesh INSTANCE_CUSTOM:
//   x = phase offset (radians)
//   y = pulse frequency (0.0 = steady floodlight, >0.0 = aviation red beacon strobe)
//   z = peak HDR multiplier (exceeds selective glow_hdr_threshold = 1.38)
//   w = color mix (0.0 = aviation red beacon, 1.0 = warm industrial sodium floodlight)

uniform float brightness_scale : hint_range(0.2, 2.5) = 1.0;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	float phase = v_custom.x;
	float freq = v_custom.y;
	float peak_hdr = max(v_custom.z, 1.0);
	float cmix = clamp(v_custom.w, 0.0, 1.0);

	vec3 red_col = vec3(1.0, 0.055, 0.025);
	vec3 warm_col = vec3(1.0, 0.72, 0.30);
	vec3 base_col = mix(red_col, warm_col, cmix);

	float pulse = 1.0;
	if (freq > 0.01) {
		float s = max(sin(TIME * freq + phase), 0.0001);
		pulse = 0.28 + 0.72 * pow(s, 4.0);
	}
	ALBEDO = base_col * peak_hdr * pulse * brightness_scale;
}
