shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Phase 2.5 Oil Rig mobile PBR steel & deck shader (iOS Metal, 60 FPS).
// - Samples exact authored UV atlases (albedo, normal, ORM) with zero triplanar override.
// - FRONT_FACING-safe world normal handles inverted-winding GLB faces cleanly so
//   upward-facing horizontal steel decks always receive reflective puddles & oil slicks.
// - High PBR contrast: matte weathered rust (roughness 0.88) vs glossy painted marine
//   metal (roughness 0.38) vs wet oil/water puddles (roughness 0.04-0.06, ReflectionProbe).
// - World-space splash zone near sea level (y < 10.5 m) and subtle salt-air rust runoff.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool is_deck_atlas = false;
uniform float rust_roughness : hint_range(0.70, 0.98) = 0.88;
uniform float paint_roughness : hint_range(0.20, 0.60) = 0.38;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.56;
uniform float oil_slick_strength : hint_range(0.0, 1.0) = 0.55;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float splash_height : hint_range(2.0, 20.0) = 10.5;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.62;

varying vec3 v_world;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
			u.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Exact authored UV sampling (preserves all atlas tiles & panel seams).
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 n_ts = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	vec3 orm = texture(orm_tex, UV).rgb;

	// Flip world normal for inverted-winding GLB faces so decks stay upward-facing.
	vec3 wn = normalize(FRONT_FACING ? v_world_normal : -v_world_normal);
	float up_fac = smoothstep(0.62, 0.88, wn.y);
	float side_fac = 1.0 - up_fac;
	float view_dist = length(CAMERA_POSITION_WORLD - v_world);
	float detail_fade = 1.0 - smoothstep(220.0, 420.0, view_dist);

	// 4x4 atlas tile index (row 0 = top / v near 0).
	vec2 uvw = fract(UV);
	int tx = clamp(int(floor(uvw.x * 4.0)), 0, 3);
	int ty = clamp(int(floor(uvw.y * 4.0)), 0, 3);

	// Subtle per-pixel rust chroma detector (catches blotches & vertical rust streaks inside mixed tiles).
	float rust_chroma = clamp((alb.r - alb.b) * 1.9, 0.0, 1.0)
			* clamp((alb.r - alb.g) * 2.2 + 0.15, 0.0, 1.0)
			* smoothstep(0.03, 0.14, alb.r);
	float luma = dot(alb, vec3(0.2126, 0.7152, 0.0722));
	float orm_r = clamp(orm.g, 0.0, 1.0);
	float orm_m = clamp(orm.b, 0.0, 1.0);

	// Classify base PBR response per atlas tile: rust (0.88) vs painted marine metal (0.38) vs steel vs concrete.
	float base_rough = paint_roughness;
	float base_metal = 0.18;
	float base_spec = 0.58;
	float is_rust_tile = 0.0;
	float is_concrete = 0.0;

	if (is_deck_atlas) {
		if ((tx == 3 && (ty == 1 || ty == 2))) {
			// Treadplate heavy rust tiles
			is_rust_tile = 1.0;
			base_rough = rust_roughness;
			base_metal = 0.02;
			base_spec = 0.14;
		} else if (tx == 0 && ty == 0) {
			// White/rust blotched steel
			is_rust_tile = clamp(rust_chroma * 1.35, 0.0, 1.0);
			base_rough = mix(paint_roughness, rust_roughness, is_rust_tile);
			base_metal = mix(0.18, 0.02, is_rust_tile);
			base_spec = mix(0.56, 0.14, is_rust_tile);
		} else if (tx == 2 && ty == 0) {
			// Grey plate with heavy rust speckling
			is_rust_tile = clamp(rust_chroma * 1.4, 0.0, 1.0);
			base_rough = mix(0.46, rust_roughness, is_rust_tile);
			base_metal = mix(0.32, 0.02, is_rust_tile);
			base_spec = mix(0.58, 0.14, is_rust_tile);
		} else if ((tx == 2 && ty == 1) || (tx == 3 && ty == 0)) {
			// Light concrete / matte white deck plate
			is_concrete = 1.0;
			base_rough = 0.80;
			base_metal = 0.0;
			base_spec = 0.20;
		} else if (tx == 2 && ty == 2) {
			// Dark bare steel plates
			base_rough = 0.36;
			base_metal = clamp(max(orm_m * 0.84, 0.42), 0.32, 0.82);
			base_spec = 0.68;
		} else if (tx == 1 && ty == 1) {
			// Grimy industrial steel
			base_rough = 0.42;
			base_metal = 0.34;
			base_spec = 0.60;
		} else {
			// Painted marine metal (green/olive/red/blue/orange/yellow/stripes)
			base_rough = paint_roughness;
			base_metal = 0.18;
			base_spec = 0.58;
		}
	} else {
		if ((tx == 0 && ty == 1) || (tx == 3 && ty == 1) || (tx == 0 && ty == 2) || (tx == 3 && ty == 3)) {
			// Heavy weathered rust panels & treadplate
			is_rust_tile = 1.0;
			base_rough = rust_roughness;
			base_metal = 0.02;
			base_spec = 0.14;
		} else if (tx == 0 && ty == 0) {
			// White painted panel with rust mottling
			is_rust_tile = clamp(rust_chroma * 1.4, 0.0, 1.0);
			base_rough = mix(paint_roughness, rust_roughness, is_rust_tile);
			base_metal = mix(0.16, 0.02, is_rust_tile);
			base_spec = mix(0.56, 0.14, is_rust_tile);
		} else if (tx == 3 && ty == 0) {
			// Offshore safety orange with dark rust drip streaks
			float dark_streak = clamp(1.0 - smoothstep(0.08, 0.24, luma), 0.0, 1.0);
			is_rust_tile = clamp(max(dark_streak * 0.9, rust_chroma * 0.35), 0.0, 1.0);
			base_rough = mix(paint_roughness, rust_roughness, is_rust_tile);
			base_metal = mix(0.16, 0.02, is_rust_tile);
			base_spec = mix(0.58, 0.14, is_rust_tile);
		} else if (tx == 0 && ty == 3) {
			// Caisson / structural concrete
			is_concrete = 1.0;
			base_rough = 0.84;
			base_metal = 0.0;
			base_spec = 0.16;
		} else if ((tx == 1 && ty == 1) || (tx == 2 && ty == 1) || (tx == 2 && ty == 3)) {
			// Bare/dark industrial steel trusses, beams & diamond plate
			float rust_bit = clamp(rust_chroma * 0.9, 0.0, 0.6);
			base_rough = mix(0.40, rust_roughness, rust_bit);
			base_metal = mix(clamp(max(orm_m * 0.82, 0.38), 0.28, 0.80), 0.02, rust_bit);
			base_spec = mix(0.66, 0.14, rust_bit);
		} else {
			// Painted marine metal (dark charcoal, olive, hazard stripes, steel grey)
			base_rough = paint_roughness;
			base_metal = 0.20;
			base_spec = 0.58;
		}
	}

	// Fine roughness micro-variation driven by authored ORM green channel.
	float rough = clamp(base_rough + (orm_r - 0.72) * 0.16, 0.22, 0.96);
	float metal = base_metal;
	float spec = base_spec;

	// World-space macro breakup to keep huge flat plates looking lived-in.
	float n_macro = vnoise2(v_world.xz * 0.045 + vec2(v_world.y * 0.03, -v_world.y * 0.02));
	float n_med = vnoise2(v_world.xz * 0.16 + vec2(17.3, 9.1));
	float n_fine = vnoise2(v_world.xz * 0.52 + vec2(-6.7, 23.4));
	alb *= mix(0.92, 1.08, n_macro * 0.62 + n_med * 0.38);

	// Subtle North Sea salt-air vertical rust streaks on vertical walls & legs.
	float n_drip = vnoise2(vec2((v_world.x + v_world.z) * 0.38, v_world.y * 0.08));
	float n_drip2 = vnoise2(vec2((v_world.x - v_world.z) * 0.72, v_world.y * 0.16 + 3.1));
	float side_rust = smoothstep(0.68, 0.90, n_drip * 0.64 + n_drip2 * 0.36) * side_fac * (1.0 - is_rust_tile * 0.7) * 0.36;
	vec3 rust_tint = mix(vec3(0.32, 0.13, 0.05), vec3(0.18, 0.08, 0.04), n_drip2);
	alb = mix(alb, rust_tint, side_rust * 0.78);
	rough = mix(rough, rust_roughness, side_rust * 0.92);
	metal = mix(metal, 0.02, side_rust * 0.9);
	spec = mix(spec, 0.14, side_rust * 0.9);

	// Ocean wave splash zone on lower pilings, corner caissons & tanker hull.
	float splash_top = splash_height + (n_macro - 0.5) * 3.2 + (n_drip - 0.5) * 1.6;
	float splash_mask = (1.0 - smoothstep(splash_top - 3.0, splash_top + 1.2, v_world.y))
			* smoothstep(-4.0, -0.5, v_world.y);
	float algae_mask = (1.0 - smoothstep(0.8, 3.6 + (n_med - 0.5) * 1.2, v_world.y))
			* smoothstep(-2.0, 0.0, v_world.y);
	alb = mix(alb, alb * 0.56, splash_mask * 0.85);
	alb = mix(alb, alb * vec3(0.55, 0.72, 0.52), algae_mask * 0.55);
	rough = mix(rough, 0.15, splash_mask * 0.90);
	spec = mix(spec, 0.80, splash_mask * 0.85);

	// ---- Wet industrial steel deck puddles & iridescent oil slicks ----
	float deck_zone = up_fac * smoothstep(10.0, 15.0, v_world.y) * detail_fade;
	float puddle_amt = clamp(puddle_coverage + rain_wetness * 0.34, 0.0, 0.95);
	float p_noise = n_macro * 0.44 + n_med * 0.36 + n_fine * 0.20;
	float p_raw = smoothstep(mix(0.68, 0.36, puddle_amt), mix(0.90, 0.62, puddle_amt), p_noise);
	float damp_rim = smoothstep(0.04, 0.58, p_raw) * deck_zone;
	float puddle_core = smoothstep(0.36, 0.82, p_raw) * deck_zone;

	// Dark petroleum oil slick sub-mask inside puddles with subtle thin-film sheen.
	float oil_n = vnoise2(v_world.xz * 0.29 + vec2(4.2, -12.7));
	float oil_mask = puddle_core * smoothstep(0.46, 0.76, oil_n * 0.68 + n_fine * 0.32) * oil_slick_strength;

	// Damp halo darkens steel and lowers roughness; puddle core mirrors ReflectionProbe & sky.
	alb *= mix(1.0, 0.74, damp_rim * 0.70);
	alb *= mix(1.0, 0.50, puddle_core * 0.85);
	alb *= mix(1.0, 0.68, oil_mask * 0.70);

	// Subtle thin-film rainbow iridescence on grazing oil slick angles.
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world);
	float ndv = clamp(dot(view_dir, wn), 0.001, 1.0);
	float film_t = ndv * 5.2 + oil_n * 3.1 + n_fine * 1.4;
	vec3 film_col = 0.5 + 0.5 * cos(film_t + vec3(0.0, 2.094, 4.188));
	float film_vis = oil_mask * (0.28 + 0.72 * pow(max(1.0 - ndv, 0.0001), 2.4)) * 0.14;
	alb = mix(alb, film_col * 0.36 + alb * 0.64, clamp(film_vis, 0.0, 0.18));

	rough = mix(rough, 0.22, damp_rim * 0.78);
	rough = mix(rough, mix(0.068, 0.042, rain_wetness), puddle_core * 0.94);
	rough = mix(rough, 0.040, oil_mask * 0.82);

	metal = mix(metal, 0.24, puddle_core * 0.58);
	metal = mix(metal, 0.36, oil_mask * 0.50);

	spec = mix(spec, 0.68, damp_rim * 0.72);
	spec = mix(spec, 0.86, puddle_core * 0.92);

	// Rain darkens vertical faces slightly and adds sheen without wiping out rust/paint contrast.
	float rain_side = rain_wetness * side_fac;
	alb *= mix(1.0, 0.84, rain_side * 0.65);
	rough = mix(rough, min(rough, mix(0.32, 0.48, is_rust_tile)), rain_side * 0.55);

	// Flatten normal map inside standing water puddles so ReflectionProbes read mirror-crisp.
	float n_depth = normal_strength * (1.0 - puddle_core * 0.92) * (1.0 - splash_mask * 0.45);
	NORMAL_MAP = normalize(n_ts) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = clamp(n_depth, 0.04, 1.5);

	float ao_val = clamp(orm.r * (1.0 - puddle_core * 0.14 - splash_mask * 0.20 - is_concrete * 0.06 - side_fac * 0.06), 0.20, 1.0);
	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.03, 0.98);
	METALLIC = clamp(metal, 0.0, 0.88);
	SPECULAR = clamp(spec, 0.08, 1.0);
	AO = ao_val;
	AO_LIGHT_AFFECT = ao_strength;
}
