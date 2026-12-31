shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Organic mobile Carpathian forest terrain shader for lis_forest_freestyle (iOS Metal 60 FPS).
// - Dual-scale rotated world-space sampling eliminates repetitive tiling from low & high altitude.
// - Multi-octave FBM noise breaks up sharp polygonal slope/riverbank transitions.
// - True 3D triplanar rock projection on steep cliffs & riverbanks prevents stretched triangles.
// - Natural lush alpine pine-mountain perspective (replaces snowy cyan wash on distant ridges).

uniform sampler2D tex_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cliff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_dirt_tex = false;
uniform sampler2D tex_floor_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cliff_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 floor_tint : source_color = vec3(0.50, 0.59, 0.34);
uniform vec3 moss_tint : source_color = vec3(0.35, 0.52, 0.27);
uniform vec3 cliff_tint : source_color = vec3(0.54, 0.54, 0.50);
uniform vec3 dirt_tint : source_color = vec3(0.58, 0.46, 0.34);
uniform float water_level = -12.0;
uniform float rain_wetness = 0.0;
uniform vec3 sun_dir = vec3(0.80, 0.40, -0.44);
uniform vec3 ridge_haze_color : source_color = vec3(0.42, 0.52, 0.58);
uniform float ridge_haze_strength = 0.20;

varying vec3 v_world;
varying vec3 v_world_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = vnoise(p) * 0.56;
	v += vnoise(p * 2.11 + vec2(14.7, -9.3)) * 0.29;
	v += vnoise(p * 4.37 + vec2(-11.2, 21.8)) * 0.15;
	return v;
}

vec2 rot_uv(vec2 p) {
	return vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);
}

vec3 cliff_layer(sampler2D tex, vec3 p, vec3 dx, vec3 dy, vec3 weights, float scale) {
	float side = 0.078 * scale;
	float top = 0.072 * scale;
	return textureGrad(tex, p.zy * side, dx.zy * side, dy.zy * side).rgb * weights.x
			+ textureGrad(tex, p.xz * top, dx.xz * top, dy.xz * top).rgb * weights.y
			+ textureGrad(tex, p.xy * side, dx.xy * side, dy.xy * side).rgb * weights.z;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float dist = distance(CAMERA_POSITION_WORLD, v_world);
	float dist_far = smoothstep(36.0, 190.0, dist);
	vec3 wn = normalize(v_world_nrm);

	// Dual-scale rotated world UV sampling kills tiling on flat meadows and hills alike.
	vec2 wuv = v_world.xz * 0.092;
	vec2 wuv_far = rot_uv(v_world.xz) * 0.031 + vec2(9.4, -6.2);
	float blend_far = 0.28 + 0.38 * dist_far;

	vec3 col_floor = mix(texture(tex_floor, wuv).rgb, texture(tex_floor, wuv_far).rgb, blend_far) * floor_tint;
	vec3 col_moss = mix(texture(tex_moss, wuv * 0.74).rgb, texture(tex_moss, wuv_far * 0.82).rgb, blend_far) * moss_tint;

	// Organic multi-octave FBM biome variation (eliminates geometric sine bands & sharp polygon seams).
	float f_broad = fbm3(v_world.xz * 0.014 + vec2(3.7, -5.1));
	float f_med = fbm3(v_world.xz * 0.055 + vec2(-18.4, 12.6));
	float f_fine = vnoise(v_world.xz * 0.22 + vec2(7.1, 4.9));

	float moss_w = clamp(0.42 + (f_broad - 0.5) * 0.55 + (f_med - 0.5) * 0.35
			+ smoothstep(2.0, 28.0, v_world.y) * 0.14, 0.06, 0.94);
	vec3 ground = mix(col_floor, col_moss, moss_w);

	// Warm pine-needle & woodland soil clearings on gentle ground.
	float slope = clamp(wn.y, 0.0, 1.0);
	float dirt_n = f_med * 0.62 + (1.0 - f_broad) * 0.38;
	float dirt_mask = smoothstep(0.52, 0.78, dirt_n) * smoothstep(0.82, 0.94, slope);
	// Take derivatives before branching to preserve mip selection at mask edges.
	vec3 dx = dFdx(v_world);
	vec3 dy = dFdy(v_world);
	if (has_dirt_tex && dirt_mask > 0.0) {
		float far_scale = 0.031 * 1.6;
		vec3 col_dirt = mix(textureGrad(tex_dirt, v_world.xz * 0.13, dx.xz * 0.13, dy.xz * 0.13).rgb,
				textureGrad(tex_dirt, wuv_far * 1.6, rot_uv(dx.xz) * far_scale, rot_uv(dy.xz) * far_scale).rgb, 0.35) * dirt_tint;
		ground = mix(ground, col_dirt, dirt_mask * 0.52);
	} else if (!has_dirt_tex) {
		ground = mix(ground, ground * vec3(1.10, 0.94, 0.76), dirt_mask * 0.34);
	}

	// Organic rock strata & smooth perturbed slope/riverbank transitions (zero razor-sharp triangle edges!).
	float slope_jit = (f_med - 0.5) * 0.20 + (f_fine - 0.5) * 0.09;
	float rock_slope = smoothstep(0.86, 0.46, slope + slope_jit);
	float shore_jit = (f_med - 0.5) * 2.2 + (f_fine - 0.5) * 0.9;
	float shore_rock = 1.0 - smoothstep(water_level - 0.8, water_level + 4.8 + shore_jit, v_world.y);
	// Add earthy damp gravel bank transition between green forest floor and stone riverbank.
	float bank_earth = smoothstep(water_level + 1.0, water_level + 3.4, v_world.y)
			* (1.0 - smoothstep(water_level + 3.4, water_level + 7.2 + shore_jit, v_world.y));
	ground = mix(ground, dirt_tint * 0.68, bank_earth * 0.45);

	float rock_w = clamp(max(rock_slope, shore_rock * 0.78), 0.0, 1.0);
	float nrm_fade = 1.0 - smoothstep(50.0, 230.0, dist);
	vec3 col = ground;
	vec3 n_blend = vec3(0.5, 0.5, 1.0);
	if (nrm_fade > 0.0 && rock_w < 1.0) {
		float floor_scale = 0.092 * 1.4;
		n_blend = textureGrad(tex_floor_nor, wuv * 1.4, dx.xz * floor_scale, dy.xz * floor_scale).rgb;
	}
	// Skip all six triplanar samples where the rock layer has zero weight.
	if (rock_w > 0.0) {
		vec3 bw = wn * wn;
		bw *= bw;
		bw /= max(bw.x + bw.y + bw.z, 0.0001);
		vec3 col_cliff = cliff_layer(tex_cliff, v_world, dx, dy, bw, 1.0) * cliff_tint;
		vec3 mossy_cliff = mix(col_cliff, col_moss * 0.82, smoothstep(0.55, 0.82, f_med) * smoothstep(0.35, 0.72, slope) * 0.48);
		col = mix(ground, mossy_cliff, rock_w);
		if (nrm_fade > 0.0) {
			vec3 n_cliff = cliff_layer(tex_cliff_nor, v_world, dx, dy, bw, 1.2);
			n_blend = mix(n_blend, n_cliff, rock_w);
		}
	}

	// Subtle macro tonal variation across hillsides so large ridges look lush and organic.
	col *= mix(0.86, 1.14, f_broad * 0.65 + f_med * 0.35);

	// Wet shoreline darkening + rain-only damp flat hollows.
	float wet_shore = 1.0 - smoothstep(water_level - 0.5, water_level + 2.4 + shore_jit * 0.4, v_world.y);
	float flat_mask = smoothstep(0.955, 0.992, slope);
	float puddle_w = clamp(rain_wetness * smoothstep(0.58, 0.82, f_med) * flat_mask * (1.0 - rock_w), 0.0, 1.0);
	col = mix(col, col * vec3(0.52, 0.54, 0.50), max(wet_shore * 0.68, puddle_w * 0.42));

	// Lush forested Carpathian distant ridge blend (deep spruce green + granite crags, never snowy cyan).
	float far_fade = smoothstep(170.0, 560.0, dist);
	vec3 alpine_far = mix(vec3(0.11, 0.19, 0.10), vec3(0.17, 0.25, 0.15), moss_w) * (0.86 + 0.24 * f_broad);
	alpine_far = mix(alpine_far, vec3(0.27, 0.28, 0.27), rock_w * 0.68);
	col = mix(col, alpine_far, far_fade * 0.44);

	// Subtle atmospheric woodland ridge haze (natural muted blue-grey mist, no cyan snow tint!).
	float ridge_t = smoothstep(240.0, 920.0, dist) * (0.40 + 0.60 * smoothstep(0.0, 56.0, v_world.y));
	float sun_facing = clamp(dot(normalize(sun_dir), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	vec3 haze_col = ridge_haze_color * (0.94 + 0.08 * sun_facing);
	col = mix(col, haze_col, clamp(ridge_t * ridge_haze_strength, 0.0, 0.42));

	// Distance-faded triplanar rock + ground micro-normals.
	float nrm_keep = clamp(nrm_fade * (1.0 - max(wet_shore, puddle_w) * 0.60), 0.0, 1.0);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n_blend, nrm_keep);
	NORMAL_MAP_DEPTH = 0.82;

	float base_rough = mix(0.87, 0.96, slope);
	base_rough = mix(base_rough, 0.46, wet_shore * 0.62);
	base_rough = mix(base_rough, 0.16, puddle_w * 0.80);

	ALBEDO = col;
	ROUGHNESS = base_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.12, 0.44, puddle_w) + wet_shore * 0.08;
}
