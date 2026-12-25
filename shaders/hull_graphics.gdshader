shader_type spatial;
render_mode depth_draw_never;

uniform mat4 hull_space;
uniform vec3 pigment : source_color;
uniform vec3 accent : source_color;
uniform bool repaint;
uniform bool metal_finish;
uniform int motif;
uniform int badge;
uniform sampler2D wrap_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D decal_map : source_color, filter_linear_mipmap, repeat_disable;
uniform float diameter;
uniform vec2 badge_offset;
uniform bool custom_ink;
uniform vec3 ink_color : source_color;
uniform bool vertical;
uniform bool paired;
varying vec3 p;

void vertex() {
	p = (hull_space * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= 1.00005;
}

vec2 wrap_uv(vec2 uv) {
	// Leave the centre clear on racing liveries. Mirror the two wing panels.
	vec2 wing = vec2(abs(uv.x), uv.y);
	if (motif == 1) {
		return vec2(uv.y, wing.x * 3.3 + uv.y * 0.84 - 0.16);
	}
	if (motif == 2) {
		return vec2(wing.x, uv.y - wing.x * 0.38) * 5.0 + vec2(0.0, 0.42);
	}
	if (motif == 3) {
		return vec2(uv.x * 2.6 + 0.5, uv.y * 4.6);
	}
	if (motif == 4) {
		return uv * 4.1;
	}
	if (motif == 5) {
		return wing * vec2(3.6, 5.2) + vec2(0.0, 0.56);
	}
	return vec2(wing.x * 2.3, uv.y * 4.0 + wing.x * 1.1);
}

void fragment() {
	vec2 uv = vertical ? vec2(p.x + p.z * 0.45, -p.y) : vec2(p.x, p.z + p.y * 0.45);
	vec3 mask = vec3(0.0);
	if (motif > 0) {
		mask = texture(wrap_map, wrap_uv(uv)).rgb;
	}
	vec4 decal = vec4(0.0);
	if (badge > 0) {
		vec2 local = vertical ? vec2(p.x, 0.43 - p.y) : p.xz;
		if (paired) {
			local = vec2(abs(p.x) - 0.116, p.z + 0.042);
		}
		vec2 st = (local - badge_offset) / diameter + 0.5;
		vec3 normal = normalize(cross(dFdx(p), dFdy(p)));
		bool cover = vertical ? abs(normal.z) > 0.45 : (abs(normal.y) > 0.46 && p.y >= -0.025);
		decal = texture(decal_map, st);
		if (!cover || max(abs(st.x - 0.5), abs(st.y - 0.5)) > 0.5) {
			decal.a = 0.0;
		}
	}
	float ink = min(dot(mask, vec3(1.0)), 1.0);
	float base = repaint ? 1.0 : ink;
	float opacity = mix(base, 1.0, decal.a);
	if (opacity < 0.015) {
		discard;
	}
	vec3 graphite = vec3(0.008, 0.013, 0.027);
	vec3 pearl = vec3(0.76, 0.87, 0.98);
	// Checkerboard already has pearl squares, even on dark paint.
	vec3 contrast = motif != 2 && dot(pigment, vec3(0.25, 0.65, 0.1)) < 0.16 ? pearl : graphite;
	if (custom_ink) {
		contrast = ink_color;
		if (dot(ink_color, vec3(0.25, 0.65, 0.1)) > 0.55) {
			pearl = graphite;
		}
	}
	vec3 paint = pigment * (base - ink) + contrast * mask.r + accent * mask.g + pearl * mask.b;
	float metal = metal_finish && repaint ? (1.0 - ink) * (1.0 - decal.a) : 0.0;
	ALBEDO = mix(paint * (0.24 + metal * 0.14), decal.rgb * 0.16, decal.a) / opacity;
	EMISSION = mix(paint * 0.065, decal.rgb * 0.36, decal.a) / opacity;
	METALLIC = metal * 0.56;
	ROUGHNESS = mix(0.44 - metal * 0.16, 0.54, decal.a);
	SPECULAR = 0.19;
	ALPHA = opacity;
}
