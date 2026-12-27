shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Dedicated Translucent Polycarbonate PBR Shader for propellers & prop guards.
// Separate pipeline from opaque surfaces so solid chassis parts keep full opaque depth
// pre-pass with zero sorting glitches, while translucent blades exhibit realistic Fresnel
// edge thickness, crisp studio clearcoat reflections, and clean LOWSPEC performance.

uniform bool is_crystal = false;
uniform bool freestyle = false;
uniform bool clear_shell = false;
uniform int finish_id = 0;
uniform int finish_zone = 0;
uniform sampler2D finish_mask : filter_linear_mipmap, repeat_enable;
uniform vec3 part_center;
uniform vec3 part_extent = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.0, 0.898, 1.0);
uniform vec3 secondary_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float opacity_val : hint_range(0.18, 0.96) = 0.54;
uniform float roughness_val : hint_range(0.04, 0.95) = 0.18;
uniform float specular_val : hint_range(0.0, 1.0) = 0.68;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.80;
uniform float clearcoat_rough_val : hint_range(0.02, 0.8) = 0.07;
uniform int quality_tier : hint_range(0, 2) = 1;

// Stage 8: Translucent propeller scratching & dust frosting
uniform sampler2D wear_mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wear_params = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec3 wear_zone_mult = vec3(1.0, 1.0, 1.0);
uniform vec3 wear_dirt_color : source_color = vec3(0.455, 0.384, 0.306);

varying vec3 v_local_p;
varying vec3 v_local_n;

void vertex() {
	v_local_p = VERTEX;
	v_local_n = NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.4);

	// Real polycarbonate stays clear in the thin center and deepens at grazing edges
	vec3 center_col = mix(base_color, base_color * 1.15, 0.35);
	vec3 edge_col = mix(center_col, base_color * 1.35 + vec3(0.08), fresnel * 0.65);
	float alpha = clamp(opacity_val * 0.84 + fresnel * (1.0 - opacity_val * 0.55) * 0.68, 0.18, 0.94);
	float rough = clamp(roughness_val, 0.06, 0.90);
	float cc = quality_tier == 0 ? 0.0 : clearcoat_val;

	// Normalize radial distance across all rotor scales and spin axes
	// (unit-diameter modular props, native freestyle/hex/stealth rotors, and Z-axis pushers).
	vec3 p_ext = max(part_extent, vec3(0.0001));
	vec3 p_norm = (v_local_p - part_center) / p_ext;
	float radius;
	if (p_ext.z < min(p_ext.x, p_ext.y)) {
		radius = length(p_norm.xy);
	} else if (p_ext.x < min(p_ext.y, p_ext.z)) {
		radius = length(p_norm.yz);
	} else {
		radius = length(p_norm.xz);
	}
	vec3 glow = vec3(0.0);
	float met_val = 0.0;
	if (finish_zone == 8 && finish_id > 1) {
		rough = finish_id == 2 || finish_id == 7 ? 0.38 : 0.245;
		cc *= 0.55;
		alpha = max(alpha,0.63+fresnel*0.22);
		if (finish_id>=13 && finish_id<=16) {
			float tip = smoothstep(0.64, 1.0, radius);
			float fleck = texture(finish_mask, p_norm.xz * 1.45 + p_norm.xy * 0.65).b;
			rough = 0.12 + 0.06 * fresnel;
			cc = quality_tier == 0 ? 0.0 : 0.94;
			if (finish_id == 13) {
				// Galaxy: sleek high-gloss midnight-indigo composite with crisp cyan-violet specular edge
				edge_col = mix(vec3(0.012, 0.020, 0.048), vec3(0.042, 0.052, 0.125), tip * 0.60 + fresnel * 0.45);
				alpha = clamp(0.90 + 0.08 * fresnel, 0.88, 0.98);
				met_val = 0.30;
				rough = 0.11 + 0.05 * fresnel;
				glow = vec3(0.24, 0.50, 0.92) * (0.04 * tip + 0.18 * smoothstep(0.88, 0.98, fleck) + 0.14 * fresnel * fresnel);
			} else if (finish_id == 14) {
				// Abyss: rich bioluminescent sea-glass polycarbonate
				edge_col = mix(vec3(0.014, 0.18, 0.23), vec3(0.07, 0.66, 0.74), tip);
				alpha = clamp(0.68 + 0.24 * fresnel, 0.58, 0.94);
				met_val = 0.12;
				glow = vec3(0.02, 0.40, 0.50) * (0.24 * tip + 0.28 * fresnel);
			} else if (finish_id == 15) {
				// Violet Storm: smoked amethyst with a narrow lavender edge.
				edge_col = mix(vec3(0.022, 0.010, 0.045), vec3(0.135, 0.052, 0.32), tip);
				alpha = clamp(0.84 + 0.12 * fresnel, 0.78, 0.96);
				met_val = 0.24;
				glow = vec3(0.18, 0.085, 0.42) * tip * (0.09 + 0.26 * fresnel);
			} else {
				// Crystal: crisp frosted clear polycarbonate glass blades with ice-white specular rim
				edge_col = mix(vec3(0.26, 0.32, 0.38), vec3(0.74, 0.82, 0.90), fresnel);
				alpha = clamp(0.28 + 0.46 * fresnel, 0.26, 0.84);
				rough = 0.10 + 0.06 * fresnel;
				glow = vec3(0.34, 0.42, 0.50) * fresnel * 0.24;
			}
		} else if (finish_id == 8 || finish_id == 11 || finish_id == 7) {
			float edge = smoothstep(0.78,1.0,radius);
			vec3 root = secondary_color;
			if (radius > 0.78) {
				edge_col = mix(root,base_color,edge);
			}
			float intensity = finish_id == 11 ? 0.64 : (finish_id == 8 ? 0.32 : 0.0);
			glow = base_color*edge*intensity;
		} else if (finish_id == 5) {
			vec3 film = mix(vec3(0.21,0.62,0.71),vec3(0.53,0.35,0.73),0.5+0.5*cos(12.0*ndv));
			edge_col = mix(edge_col,film,0.16+0.52*fresnel+0.21*smoothstep(0.78,1.0,radius));
		}
	}
	if (finish_id == 1) {
		vec3 p = (v_local_p - part_center) / max(max(p_ext.x,p_ext.y),p_ext.z);
		vec2 frost_uv = (p_ext.z < min(p_ext.x, p_ext.y)) ? (p.xy + p.zz * 0.17) : (p_ext.x < p_ext.y ? p.yz + p.xx*0.17 : p.xz + p.yy*0.17);
		float flurry = texture(finish_mask, frost_uv * 2.1).b;
		float frost = is_crystal ? smoothstep(0.42,0.85,flurry)*0.62 :
			smoothstep(0.88,1.32,radius+flurry*0.47);
		edge_col = mix(edge_col*(0.23+0.74*flurry),vec3(0.68,0.87,0.98),frost*0.39+0.11*fresnel);
		alpha = clamp(alpha*0.92+0.16*frost+0.04*flurry,0.38,0.83);
		rough = 0.16 + frost*0.31;
	}
	if (freestyle && finish_zone == 8 && finish_id > 0) {
		// Both blade and tip slots use the same satin resin under their pigments.
		edge_col = mix(vec3(.016,.022,.032), edge_col, finish_id == 16 ? .29 : .54);
		met_val *= .34;
		rough = max(rough, .405 + .065*fresnel);
		cc *= .12;
		glow *= .32;
		if (finish_id != 16) { alpha = max(alpha, .77 + .14*fresnel); }
	}
	if (clear_shell) {
		// Suspended copper traces under clear resin, with a grazing edge.
		vec3 local_n = abs(normalize(v_local_n));
		vec2 face = local_n.y > .65 ? p_norm.xz : (local_n.x > .65 ? p_norm.zy : p_norm.xy);
		float border = max(abs(face.x),abs(face.y));
		if (finish_zone == 9) {
			face = vec2(p_norm.x + p_norm.z*.57,p_norm.y);
			border = abs(p_norm.y);
		}
		float bevel = smoothstep(.81,.98,border);
		vec2 inner = face + .07*VIEW.xy;
		float trace = abs(sin(5.0*inner.y+1.8*inner.x+sin(3.0*inner.x)));
		float foil = exp(-19.0*trace);
		float etch = exp(-42.0*abs(trace-.32));
		edge_col = mix(vec3(.042,.094,.13),vec3(.49,.21,.075),foil);
		rough = .145 + .11*etch;
		met_val = .08 + .42*foil;
		cc = quality_tier > 0 ? .58 : .0;
		alpha = clamp(.24+.43*fresnel+.29*bevel+.52*foil+.15*etch,.24,.94);
		glow = vec3(.38,.59,.73)*(.16*bevel+.19*etch+.11*fresnel);
	}
	float wear_sum = wear_params.x + wear_params.y + wear_params.z + wear_params.w;
	if (wear_sum > 0.004) {
		vec4 wm = texture(wear_mask_tex, v_local_p.xz * 7.5 + vec2(0.5));
		float scr = smoothstep(0.22, 0.78, wm.b) * clamp(wear_params.z * wear_zone_mult.z, 0.0, 1.0);
		float dst = smoothstep(0.30, 0.82, wm.r) * clamp((wear_params.y + wear_params.w * 0.8) * wear_zone_mult.y, 0.0, 1.0);
		edge_col = mix(edge_col, vec3(0.82, 0.85, 0.88), scr * 0.45);
		edge_col = mix(edge_col, wear_dirt_color, dst * 0.55);
		rough = clamp(rough + scr * 0.38 + dst * 0.45, 0.06, 0.95);
		alpha = clamp(alpha + scr * 0.18 + dst * 0.22, 0.18, 0.96);
		cc *= (1.0 - clamp(scr + dst, 0.0, 1.0) * 0.85);
	}

	ALBEDO = clamp(edge_col, vec3(0.0), vec3(1.0));
	METALLIC = met_val;
	ROUGHNESS = rough;
	SPECULAR = freestyle && finish_zone == 8 && finish_id > 0 ? .32 : specular_val;
	// LOW tier omits dual-lobe clearcoat BRDF on translucent overdraw for mobile fill-rate
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = clearcoat_rough_val;
	ALPHA = alpha;
	EMISSION = glow;
}
