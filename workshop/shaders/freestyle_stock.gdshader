shader_type spatial;
render_mode cull_disabled;

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int layer;
uniform vec3 ink : source_color;
uniform vec3 center;
uniform vec3 span;
varying vec3 p;
varying vec3 axis;

void vertex() {
	p = (VERTEX - center) / max(span, vec3(0.00001));
	axis = abs(NORMAL);
}

float band(float d, float width) {
	float aa = max(0.0005, fwidth(d) * 0.56);
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	vec2 uv = UV * (layer == 0 ? 2.45 : 2.8);
	vec3 grain_map = texture(grain, uv).rgb;
	float g = grain_map.r - 0.5;
	vec3 c = vec3(0.021, 0.025, 0.031);
	float metal = 0.13;
	float rough = 0.51;
	float depth = 0.12;
	if (layer == 0) {
		// Satin twill and exposed laminate at cut edges.
		float cut = 1.0 - smoothstep(0.3, 0.86, axis.y);
		float ply = cos(p.y * 89.0) * (1.0 - smoothstep(0.012, 0.041, fwidth(p.y)));
		c *= (1.0 + 1.18*g) * (1.0 + cut * (0.16 + 0.18*ply));
		metal = 0.28;
		rough = 0.42 + cut*0.08;
		depth = 0.21;
	} else if (layer == 1) {
		// Nylon tape with woven selvedges.
		float seam = band(abs(p.z)-0.463, 0.012) + band(abs(p.z)-0.37, 0.012);
		c = vec3(0.013,0.016,0.021)*(1.0+1.3*g)+vec3(0.048)*seam;
		rough = 0.84;
		metal = 0.0;
		depth = 0.32;
	} else if (layer == 2) {
		// Shrink sleeve, crimped ends and a small screen-printed flight mark.
		float cap = smoothstep(0.412,0.425,abs(p.z));
		float rib = band(abs(p.z)-0.423,0.006);
		float groove = band(fract(p.y * 5.0)-0.5,0.038) * (1.0-axis.y);
		float stripe = band(p.y+0.26,0.025) + band(p.y+0.32,0.007);
		c = mix(vec3(0.054,0.064,0.078),vec3(0.024,0.029,0.038),cap);
		c *= (1.0-0.24*groove-0.46*rib);
		c = mix(c,ink, stripe*0.81);
		float chevron = p.y - abs(p.x)*0.57;
		float stamp = (band(chevron+0.015,0.033)+band(chevron-0.092,0.021))
			* band(p.x,0.18) * smoothstep(0.91,0.98,axis.z);
		c = mix(c,vec3(0.38,0.42,0.47),stamp);
		rough = 0.45 + 0.09*cap + 0.11*groove;
	} else if (layer == 3) {
		// Dark anodised cable clips, narrow brushed witness marks.
		float lane = abs(p.x) + abs(p.z);
		float trim = band(lane-0.62,0.018) + band(lane-0.84,0.014);
		c = mix(vec3(0.049,0.041,0.035), ink*0.72, max(trim,1.0-axis.y));
		rough = 0.45;
		metal = 0.58;
	} else {
		c *= 1.0 + 0.46*g;
		rough = 0.56;
	}
	ALBEDO = c*(0.99+0.12*g);
	ROUGHNESS = rough + (grain_map.g-0.5)*0.13;
	SPECULAR = 0.35;
	METALLIC = metal;
	AO = mix(1.0,grain_map.b,0.38);
	NORMAL_MAP = texture(relief, uv).rgb;
	NORMAL_MAP_DEPTH = depth;
}
