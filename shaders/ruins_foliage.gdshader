shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D foliage : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	vec4 texel = texture(foliage, UV);
	// Some RGB-only atlas exports store black in place of the cutout mask.
	if (texel.a < 0.45 || max(max(texel.r, texel.g), texel.b) < 0.012) {
		discard;
	}
	ALBEDO = texel.rgb * tint.rgb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.12;
	BACKLIGHT = ALBEDO * 0.35;
}
