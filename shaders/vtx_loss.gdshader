shader_type canvas_item;
render_mode unshaded;

float noise(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	float tick = mod(floor(TIME * 30.0), 256.0);
	vec2 pixel = floor(FRAGCOORD.xy * 0.58);
	float row = noise(vec2(pixel.y, tick));
	float tear = step(0.88, noise(vec2(floor(pixel.y / 8.0), tick)));
	float roll = smoothstep(0.89, 1.0, fract(UV.y + TIME * 1.6));
	pixel.x += floor(tear * row * 75.0);
	pixel.y += tick * 53.0;
	float snow = noise(pixel);
	vec3 rgb = mix(vec3(snow), vec3(noise(pixel + vec2(4., 0.)), snow,
			noise(pixel - vec2(4., 0.))), 0.08 + tear * 0.48);
	vec2 edge = UV - 0.5;
	float scan = 0.90 + 0.10 * cos(FRAGCOORD.y * 3.14);
	COLOR = vec4((rgb * 1.12 + row * 0.16 + roll * 0.3) * scan *
			(1.0 - dot(edge, edge) * 1.65), 1.0);
}
