shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled;

// Physical LWIR (8-14 um) thermal radiance material applied to heat-emitting
// battlefield entities when Physical FLIR vision is enabled.
// Works identically in midnight total darkness and behind IR-transmissive smoke,
// while remaining properly depth-occluded by solid terrain and concrete walls.

uniform float thermal_temp : hint_range(0.0, 1.0) = 0.85;
uniform float hot_core_boost : hint_range(0.0, 0.35) = 0.14;
uniform float pulse_amp : hint_range(0.0, 0.08) = 0.025;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	// Grazing edges radiate slightly less thermal intensity than perpendicular core panels
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float edge_cool = mix(0.76, 1.0, pow(ndotv, 0.45));
	// Rear/upper hull exhaust & engine deck warmth modulation
	float engine_grad = clamp(0.5 + v_local_pos.z * 0.08 + v_local_pos.y * 0.06, 0.0, 1.0);
	float shimmer = sin(TIME * 7.0 + v_local_pos.x * 3.1 + v_local_pos.z * 2.7) * pulse_amp;
	float radiance = clamp(thermal_temp * edge_cool + engine_grad * hot_core_boost + shimmer, 0.12, 1.0);
	// Encode calibrated thermal radiance directly in linear RGB so the FLIR bolometer
	// post-process maps it accurately into White-Hot or Black-Hot even at midnight.
	ALBEDO = vec3(radiance, radiance * 0.98, radiance * 0.92);
}
