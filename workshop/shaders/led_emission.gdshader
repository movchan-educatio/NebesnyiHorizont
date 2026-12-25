shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Drone Workshop Emission-Only LED Strip Shader (Section 17).
// Zero per-LED dynamic OmniLight3D/SpotLight3D lights — smooth GPU-driven animation
// across Forward+ and Mobile (iOS/Android), with soft low-spec glow falloff and
// safe anti-strobe brightness clamping.

uniform float led_enabled : hint_range(0.0, 1.0) = 1.0;
uniform vec3 primary_color : source_color = vec3(1.0, 0.882, 0.0);
uniform vec3 secondary_color : source_color = vec3(0.0, 0.898, 1.0);
uniform float brightness : hint_range(0.1, 2.4) = 1.25;
// 0=Static, 1=Breathing, 2=Pulse, 3=Wave, 4=Rainbow, 5=Alternating, 6=Custom Two Colors
uniform int anim_mode : hint_range(0, 6) = 0;
uniform float anim_speed : hint_range(0.2, 3.0) = 1.0;
uniform float phase_offset : hint_range(0.0, 6.28318) = 0.0;
uniform float pair_flag : hint_range(0.0, 1.0) = 0.0;
uniform int quality_tier : hint_range(0, 2) = 1;

vec3 hsv_to_rgb(vec3 c) {
	vec4 k = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + k.xyz) * 6.0 - k.www);
	return c.z * mix(k.xxx, clamp(p - k.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(abs(dot(n, v)), 0.0, 1.0);

	if (led_enabled < 0.5) {
		// Unlit frosted polycarbonate LED diffuser strip
		ALBEDO = vec3(0.18, 0.20, 0.22);
		ROUGHNESS = 0.36;
		METALLIC = 0.0;
		SPECULAR = 0.45;
		EMISSION = vec3(0.0);
	} else {
		float t = TIME * anim_speed;
		vec3 col = primary_color;
		float energy = 1.0;

		if (anim_mode == 1) {
			// Breathing: smooth comfortable sine breath (never harsh flicker)
			energy = 0.32 + 0.68 * (0.5 + 0.5 * sin(t * 2.1 + phase_offset * 0.25));
		} else if (anim_mode == 2) {
			// Pulse: rhythmic soft heartbeat wave
			float cyc = fract(t * 0.62 + phase_offset * 0.08);
			float p1 = exp(-pow((cyc - 0.18) * 9.0, 2.0));
			float p2 = exp(-pow((cyc - 0.42) * 11.0, 2.0)) * 0.65;
			energy = 0.26 + 0.74 * clamp(p1 + p2, 0.0, 1.0);
		} else if (anim_mode == 3) {
			// Wave: traveling color & intensity ribbon across drone zones + UV
			float wave_arg = t * 2.6 + phase_offset + UV.x * 4.5;
			float w = 0.5 + 0.5 * sin(wave_arg);
			col = mix(primary_color, secondary_color, smoothstep(0.25, 0.75, w));
			energy = 0.42 + 0.58 * w;
		} else if (anim_mode == 4) {
			// Rainbow: smooth HSV spectrum sweep
			float hue = fract(t * 0.18 + phase_offset * 0.15915 + UV.x * 0.35);
			col = hsv_to_rgb(vec3(hue, 0.88, 1.0));
			energy = 0.92;
		} else if (anim_mode == 5) {
			// Alternating: smooth cross-fade between pair A & pair B (zero harsh strobe)
			float alt = 0.5 + 0.5 * sin(t * 3.0 + pair_flag * 3.14159);
			col = mix(secondary_color, primary_color, smoothstep(0.2, 0.8, alt));
			energy = 0.30 + 0.70 * smoothstep(0.15, 0.85, alt);
		} else if (anim_mode == 6) {
			// Custom Two Colors: crisp front/rear or left/right dual-tone split
			col = mix(primary_color, secondary_color, pair_flag);
			energy = 1.0;
		}

		// Subtle hot center + saturated outer halo gives a realistic LED diffuser look even on LOW
		float core = mix(0.75, 1.0, pow(ndv, 1.4));
		float low_boost = quality_tier == 0 ? 1.18 : 1.0;
		vec3 emiss_col = mix(col, min(col * 1.35 + vec3(0.16), vec3(1.5)), 0.32 * core);
		float safe_energy = clamp(brightness * energy * low_boost, 0.08, 2.5);

		ALBEDO = mix(vec3(0.95), col, 0.65);
		ROUGHNESS = 0.18;
		METALLIC = 0.0;
		SPECULAR = 0.65;
		EMISSION = emiss_col * safe_energy;
	}
}
