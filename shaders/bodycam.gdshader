shader_type canvas_item;
render_mode blend_mix;

// Body-camera look for the on-foot mode: wide-angle lens with barrel
// distortion, chromatic fringing, soft rounded vignette, sensor grain,
// rolling-shutter style scan lines and a slightly washed / cold video grade.
// One screen fetch (three taps when chroma is on) - pure ALU otherwise, so it
// is affordable on the mobile renderer.  HUD widgets are drawn on top by the
// caller and stay razor sharp.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform float barrel : hint_range(0.0, 0.6) = 0.20;
uniform float lens_zoom : hint_range(0.6, 1.2) = 0.90;
uniform float chroma : hint_range(0.0, 0.02) = 0.0030;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.62;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.060;
uniform float scan_strength : hint_range(0.0, 0.3) = 0.070;
uniform float desaturate : hint_range(0.0, 1.0) = 0.22;
uniform float contrast : hint_range(0.6, 1.8) = 1.12;
uniform float exposure : hint_range(0.6, 1.6) = 1.04;
uniform vec3 grade_tint : source_color = vec3(0.95, 1.00, 0.96);
uniform float shake : hint_range(0.0, 0.02) = 0.0;
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
uniform float ads_relax : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = res.x / res.y;
	vec2 uv = SCREEN_UV;

	// Camera shake / rolling shutter wobble.
	float t = TIME;
	uv += vec2(sin(t * 31.0), cos(t * 27.0)) * shake;
	uv.x += sin(uv.y * 9.0 + t * 12.0) * shake * 0.35;

	// Digital damage glitch: horizontal tearing bands.
	if (glitch > 0.001) {
		float band = floor(uv.y * 38.0 + floor(t * 18.0) * 3.0);
		float tear = (hash21(vec2(band, floor(t * 18.0))) - 0.5);
		uv.x += tear * glitch * 0.045 * step(0.62, hash21(vec2(band * 1.7, floor(t * 12.0))));
	}

	// Barrel distortion in aspect-correct space.
	float k = barrel * (1.0 - ads_relax * 0.65);
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(p, p);
	vec2 q = p * (1.0 + k * r2) * lens_zoom;
	vec2 suv = q / vec2(aspect, 1.0) + 0.5;

	float edge = 1.0;
	vec2 ed = min(suv, 1.0 - suv);
	edge = smoothstep(0.0, 0.012, min(ed.x, ed.y));

	vec2 dir = normalize(p + vec2(0.0001));
	float ca = (chroma + glitch * 0.006) * (0.35 + r2);
	vec3 c;
	if (ca > 0.00015) {
		c.r = texture(screen_tex, clamp(suv + dir * ca, vec2(0.001), vec2(0.999))).r;
		c.g = texture(screen_tex, clamp(suv, vec2(0.001), vec2(0.999))).g;
		c.b = texture(screen_tex, clamp(suv - dir * ca, vec2(0.001), vec2(0.999))).b;
	} else {
		c = texture(screen_tex, clamp(suv, vec2(0.001), vec2(0.999))).rgb;
	}

	// Cheap video grade: exposure, S-curve, washed colour, cold-green cast.
	c *= exposure;
	c = clamp((c - 0.5) * contrast + 0.5, 0.0, 1.0);
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(luma), desaturate);
	c *= mix(grade_tint, vec3(1.0), smoothstep(0.1, 0.8, luma));

	// Fine interlace / sensor lines + moving rolling-shutter bar.
	float line = sin(SCREEN_UV.y * res.y * 3.14159);
	c *= 1.0 - (0.5 + 0.5 * line) * scan_strength;
	float bar = smoothstep(0.0, 0.12, fract(SCREEN_UV.y - t * 0.07)) * (1.0 - smoothstep(0.12, 0.2, fract(SCREEN_UV.y - t * 0.07)));
	c += bar * 0.018;

	// Sensor grain, stronger in the shadows.
	vec2 gp = floor(SCREEN_UV * res * 0.5) + floor(t * 30.0) * 19.0;
	float g = hash21(gp) - 0.5;
	c += g * grain_strength * (0.6 + 0.4 * (1.0 - luma));

	// Rounded lens vignette.
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 0.86);
	float v = smoothstep(0.30, 0.86, length(d));
	c *= 1.0 - v * v * vignette_strength;

	c *= edge;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
