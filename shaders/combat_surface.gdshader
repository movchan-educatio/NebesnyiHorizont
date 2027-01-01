shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;

uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 paint_scale = vec2(1.0);
uniform float normal_strength = 1.0;
uniform float rough = 0.76;
uniform float metal = 0.16;
uniform float dust = 0.0;
uniform bool use_vertex_color = false;
uniform bool fabric = false;
uniform bool projected = false;
// Dot with the original mesh vertex to recover height in hull space.
instance uniform vec4 hull_y = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform float scorch = 0.0;
varying float height;
varying vec2 detail_uv;

void vertex() {
	height = dot(hull_y, vec4(VERTEX, 1.0));
	detail_uv = projected ? (VERTEX.xz + VERTEX.y * vec2(0.46, 0.79)) * 0.75 : UV;
	UV *= paint_scale;
}

void fragment() {
	vec3 base = texture(paint, UV).rgb * tint.rgb;
	if (use_vertex_color) base *= COLOR.rgb;
	// RG encodes micro normals. B carries correlated paint wear in the same fetch.
	vec3 finish = texture(grain, detail_uv * (fabric ? 14.0 : 5.0)).rgb * 2.0 - 1.0;
	vec2 micro = finish.rg;
	vec2 macro = (texture(relief, UV).rg * 2.0 - 1.0) * normal_strength;
	vec2 packed_rm = texture(orm, UV).gb;
	float h = clamp(height, 0.0, 4.0);
	float sc = clamp(scorch, 0.0, 1.0);
	float soil = dust * (1.0 - smoothstep(0.02, 0.46, h + finish.b * 0.19));
	float wear = smoothstep(0.23, 0.72, length(macro) - 0.28 * finish.b) * (1.0 - soil);
	float r = rough * mix(0.59, 1.0, packed_rm.x) + finish.b * 0.12;
	if (fabric) {
		ALBEDO = base * (1.0 + micro.y * 0.09);
		ROUGHNESS = clamp(r, 0.85, 0.95);
		METALLIC = 0.0;
	} else {
		// Modulate the dust by the baked colour to retain contact shadows.
		ALBEDO = mix(base * (1.0 + finish.b * 0.13 + 0.35 * wear) + vec3(0.018, 0.017, 0.015) * wear, base * vec3(1.24, 1.04, 0.80) + vec3(0.054, 0.037, 0.022), soil);
		ROUGHNESS = clamp(r - 0.14 * wear + 0.22 * soil, 0.12, 0.97);
		METALLIC = clamp((packed_rm.y * metal + 0.32 * wear) * (1.0 - soil), 0.0, 1.0);
	}
	ALBEDO *= mix(vec3(1.0), vec3(0.135, 0.108, 0.092), sc);
	ROUGHNESS = mix(ROUGHNESS, 0.98, sc);
	METALLIC *= 1.0 - 0.85 * sc;
	NORMAL_MAP = vec3(0.5 + 0.5 * (macro + micro * (fabric ? 0.14 : 0.10)), 1.0);
}
