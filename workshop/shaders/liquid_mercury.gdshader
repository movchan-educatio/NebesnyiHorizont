shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform int finish_id;
uniform int finish_zone;
uniform vec3 base_color : source_color;
uniform mat4 drone_space_xf;
uniform vec3 ice : source_color = vec3(0.812, 0.937, 1.0);
uniform vec3 plasma : source_color = vec3(0.431, 0.784, 1.0);
varying vec3 pos;
varying mat3 field_to_view;

void vertex() {
	// Rest pose coordinates keep neighbouring panels aligned, even when exploded.
	pos = (drone_space_xf * vec4(VERTEX, 1.0)).xyz;
	mat3 axes = MODELVIEW_NORMAL_MATRIX * transpose(mat3(drone_space_xf));
	field_to_view = mat3(normalize(axes[0]), normalize(axes[1]), normalize(axes[2]));
}

void fragment() {
	vec3 p = pos * 36.0;
	float t = TIME * 0.35;
	vec3 swell = sin(p.yzx + p.zxy * 0.53 + vec3(t, -t, t * 0.6));
	vec3 folds = sin(p * 2.7 + swell * 1.8 - t);
	vec3 ripple = swell * 0.11 + folds * 0.041;
	// Transform the field with the shell, without requiring a tangent or UV map.
	vec3 n = normalize(NORMAL + field_to_view * ripple);
	NORMAL = n;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	edge *= edge;

	// Intersect two folded contours. Widen and fade subpixel filaments at distance.
	vec3 fissure = abs(fract(p * 1.34 + swell * 0.35) - 0.5);
	float bend = dot(folds, vec3(0.21, 0.16, -0.13)) + dot(fissure, vec3(0.41, -0.29, 0.22));
	float seam = sin(p.y + p.x * 0.32 + 0.47 * swell.x + bend * 0.63);
	float split = abs(sin(p.z * 0.72 - p.x + 0.52 * swell.y - bend));
	float d = min(abs(seam), abs(seam - split * 0.42) + 0.095 * split);
	float aa = min(fwidth(d), 0.5);
	float pulse = smoothstep(0.56, 1.0, cos(length(pos.xz) * 19.0 - TIME * 1.95));
	float arc = (1.0 - smoothstep(0.0, 0.021 + aa, d)) * (1.0 - smoothstep(0.1, 0.42, aa));
	float halo = 1.0 - smoothstep(0.0, 0.115, d);
	// Narrow studio highlights keep the chrome readable on maps with a flat sky.
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
	float horizon = ray.y + ray.x * 0.34;
	float strip = 1.0 - smoothstep(0.01, 0.10, abs(abs(horizon) - 0.54));
	float bounce = 1.0 - smoothstep(0.04, 0.42, abs(ray.z - 0.17 * ray.x));
	float sweep = smoothstep(0.06, 0.39, abs(horizon + ray.z * 0.42));
	float foil = 0.18 + 0.53 * sweep + 0.12 * strip;
	ALBEDO = base_color * foil * (1.0 - 0.35 * halo);
	METALLIC = 0.98;
	ROUGHNESS = 0.09 + 0.024 * folds.y;
	CLEARCOAT = 0.24;
	CLEARCOAT_ROUGHNESS = 0.1;
	vec3 cold = plasma * vec3(0.25, 0.58, 1.0);
	EMISSION = vec3(0.93, 0.96, 1.0) * (0.014 + 0.26 * strip + 0.078 * bounce) + ice * edge * 0.067
		+ (cold * halo * 0.26 + mix(plasma, ice, arc) * arc * 1.16)
		* (0.46 + 0.64 * pulse + 0.74 * edge);
}
