shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int vision_mode : hint_range(0, 3) = 0; // 0=NORMAL, 1=NVG, 2=FLIR_WHITE_HOT, 3=FLIR_BLACK_HOT
uniform float nvg_gain : hint_range(1.0, 5.0) = 2.4;
uniform float thermal_sensitivity : hint_range(0.5, 3.0) = 1.4;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.14;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.04;
uniform float night_gain : hint_range(1.0, 12.0) = 1.0;
uniform float flir_physical_pass : hint_range(0.0, 1.0) = 0.0;

float pseudo_noise(vec2 co) {
	return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 src = textureLod(screen_texture, uv, 0.0);
	vec3 c = src.rgb;

	if (vision_mode == 0) {
		COLOR = src;
	} else {
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		float gain = max(night_gain, 1.0);
		float agc = log(1.0 + lum * gain * 4.5) / log(1.0 + gain * 4.5);
		float dist_from_center = distance(uv, vec2(0.5, 0.5));
		float time_val = TIME * 25.0;
		float noise = (pseudo_noise(uv * 320.0 + fract(time_val)) - 0.5) * noise_strength;
		float scanline = sin(uv.y * 540.0) * scanline_strength * 0.05;

		if (vision_mode == 1) {
			// NVG: Auto-gated P43 green phosphor works in midnight darkness without blowing out day highlights.
			float tube = pow(clamp(lum * gain * (nvg_gain * 0.72) + 0.025, 0.0, 2.5), 0.56);
			float compressed = tube / (0.82 + 0.42 * tube);
			float amp = clamp(compressed + noise - scanline, 0.02, 1.0);
			float vig = smoothstep(0.84, 0.48, dist_from_center);
			vec3 nvg_tint = mix(vec3(0.03, 0.12, 0.05), vec3(0.22, 0.98, 0.46), amp) * vig;
			COLOR = vec4(clamp(nvg_tint, vec3(0.0), vec3(1.0)), 1.0);
		} else {
			// FLIR White-Hot / Black-Hot with local thermal edge micro-contrast & warmth weighting.
			vec2 px = vec2(0.0012, 0.0020);
			float ln = dot(textureLod(screen_texture, clamp(uv + vec2(0.0, -px.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.299, 0.587, 0.114));
			float ls = dot(textureLod(screen_texture, clamp(uv + vec2(0.0,  px.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.299, 0.587, 0.114));
			float lw = dot(textureLod(screen_texture, clamp(uv + vec2(-px.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.299, 0.587, 0.114));
			float le = dot(textureLod(screen_texture, clamp(uv + vec2( px.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.299, 0.587, 0.114));
			float edge = clamp((lum - (ln + ls + lw + le) * 0.25) * gain * 2.5, -0.18, 0.24);
			float warmth = clamp((c.r - c.b) * 1.45 + max(c.r - c.g, 0.0) * 0.70, 0.0, 1.0);
			float sky_cool = clamp((c.b - c.r) * 1.60, 0.0, 1.0) * smoothstep(0.68, 0.05, uv.y);
			float base_thermal = clamp(agc * 0.76 * (thermal_sensitivity * 0.75) + warmth * 0.36 - sky_cool * 0.28 + edge + noise * 0.35 + 0.06, 0.04, 0.98);
			// Physical FLIR signature pass: hot LWIR emitters (vehicles/infantry/fires) radiate high
			// calibrated unshaded radiance even in total darkness & behind IR-transmissive smoke,
			// while cold terrain stays subdued for razor-sharp target contrast.
			float phys_cold = clamp(lum * 0.38 + edge * 0.65 - sky_cool * 0.22 + 0.07, 0.04, 0.52);
			float phys_hot = smoothstep(0.68, 0.96, lum) * 0.98;
			float phys_thermal = clamp(max(phys_cold, phys_hot) + noise * 0.30, 0.03, 0.99);
			float thermal = mix(base_thermal, phys_thermal, flir_physical_pass);
			float vig = clamp(1.0 - dist_from_center * 0.22, 0.0, 1.0);
			if (vision_mode == 2) {
				vec3 white_hot = mix(vec3(0.05, 0.06, 0.08), vec3(0.96, 0.97, 0.99), smoothstep(0.03, 0.95, thermal)) * vig;
				COLOR = vec4(clamp(white_hot, vec3(0.0), vec3(1.0)), 1.0);
			} else {
				vec3 black_hot = mix(vec3(0.06, 0.07, 0.08), vec3(0.90, 0.92, 0.94), 1.0 - smoothstep(0.03, 0.95, thermal)) * vig;
				COLOR = vec4(clamp(black_hot, vec3(0.0), vec3(1.0)), 1.0);
			}
		}
	}
}
