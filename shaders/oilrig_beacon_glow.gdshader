shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// Phase 2.5 Oil Rig batched camera-facing halo/glare sprite (iOS Metal).
// Zero texture fetches: procedural radial glow + subtle anamorphic horizontal streak.
// Synced with oilrig_beacon_dome.gdshader via identical INSTANCE_CUSTOM layout.

uniform float brightness_scale : hint_range(0.2, 2.5) = 1.0;

varying vec4 v_custom;
varying float v_dist;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float scale_x = length(MODEL_MATRIX[0].xyz);
	float scale_y = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 world_pos = world_origin + cam_right * (VERTEX.x * scale_x) + cam_up * (VERTEX.y * scale_y) + cam_fwd * 0.15;
	v_dist = length(CAMERA_POSITION_WORLD - world_origin);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world_pos, 1.0));
}

void fragment() {
	float phase = v_custom.x;
	float freq = v_custom.y;
	float peak_hdr = max(v_custom.z, 1.0);
	float cmix = clamp(v_custom.w, 0.0, 1.0);

	vec3 red_col = vec3(1.0, 0.07, 0.03);
	vec3 warm_col = vec3(1.0, 0.72, 0.30);
	vec3 base_col = mix(red_col, warm_col, cmix);

	float pulse = 1.0;
	if (freq > 0.01) {
		float s = max(sin(TIME * freq + phase), 0.0001);
		pulse = 0.28 + 0.72 * pow(s, 4.0);
	}

	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 14.0);
	float halo = exp(-r * 3.8) * 0.55;
	float anam = exp(-abs(p.y) * 14.0) * exp(-abs(p.x) * 3.5) * 0.28;
	float edge_fade = 1.0 - smoothstep(0.75, 1.0, r);
	float falloff = (core + halo + anam) * edge_fade;

	// Slight near fade prevents camera blow-out when flying centimeters past a beacon.
	float near_safe = smoothstep(2.0, 9.0, v_dist);
	float far_fade = 1.0 - smoothstep(1400.0, 2200.0, v_dist);
	float energy = peak_hdr * pulse * brightness_scale * near_safe * far_fade * 0.36;

	ALBEDO = base_col * energy * falloff;
	ALPHA = clamp(falloff * near_safe * far_fade, 0.0, 1.0);
}
