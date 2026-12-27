// Indexed by DroneConfiguration.FINISHES. Zones: pack, textile, frame, bell,
// cage, painted panels and fittings. Coordinates stay attached to the moving mesh.
uniform int finish_id = 0;
uniform int finish_zone = 0;
uniform int airframe_id = -1;
uniform vec4 art_layout = vec4(0.15,0.5,0.09,0.016);
uniform vec3 part_origin;
uniform vec3 part_span = vec3(0.0);
uniform sampler2D finish_mask : filter_linear_mipmap, repeat_enable;
uniform vec3 part_center;
uniform vec3 part_extent = vec3(1.0);
uniform sampler2D source_ao_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 source_ao_channel = vec4(0.0);
uniform vec4 source_rough_channel = vec4(0.0,1.0,0.0,0.0);

#define WORKSHOP_FLEET
#include "res://workshop/shaders/studio_art.gdshaderinc"
#undef WORKSHOP_FLEET

float stripe(float d, float width) {
	float aa = max(fwidth(d), 0.002);
	return (1.0 - smoothstep(width-aa, width+aa, abs(d))) * min(1.0,1.6*width/aa);
}

float hazard(vec2 p) {
	float d = (p.x+p.y*0.64)*1.80;
	return stripe(fract(d)-0.5,0.24);
}

// All glyph coordinates use the same metric in both directions. The local
// AABB is never stretched to fit the type, including on tapered wing panels.
float seven(vec2 uv) {
	float dx = uv.x - 0.13*uv.y;
	float bar = stripe(uv.y-0.59,0.135)*stripe(dx,0.40);
	float leg = stripe(dx-0.39*uv.y-0.076,0.142)*stripe(uv.y+0.08,0.64);
	return max(bar,leg);
}

float race_number(vec2 uv) {
	uv.x = -uv.x;
	return max(seven(uv-vec2(0.50,0.0)),seven(uv+vec2(0.50,0.0)));
}

float race_mark(vec3 dp, vec3 dn, bool pack, bool panel) {
	vec2 pos = vec2(2.0);
	float facing = 0.0;
	if (panel && (airframe_id == 7 || airframe_id == 8 || airframe_id == 9 || airframe_id == 13)) {
		vec2 anchor = airframe_id == 7 ? vec2(-0.205,0.001) : vec2(-0.166,0.0);
		if (airframe_id == 9) { anchor = vec2(-0.15,0.024); }
		if (airframe_id == 13) { anchor = vec2(-0.154,0.294); }
		pos = (dp.xz-anchor)/(airframe_id == 13 ? 0.046 : 0.034);
		facing = dn.y;
	} else if (panel && airframe_id == 4) {
		pos = vec2(dp.z*sign(dn.x),dp.y-0.12)/0.049;
		facing = abs(dn.x);
	} else if (panel && airframe_id == 1) {
		pos = vec2(dp.x,dp.y-0.094)/0.046;
		facing = dp.z < -0.05 ? -dn.z : 0.0;
	} else if ((pack || (panel && part_span.x > 0.15 && part_span.x < 0.22 && part_span.z > 0.1 && part_span.z < 0.15)) && (airframe_id == 14 || airframe_id == 15)) {
		vec2 anchor = part_origin.zy;
		pos = vec2((dp.z-anchor.x)*sign(dn.x),dp.y-anchor.y)/0.027;
		facing = abs(dn.x);
	} else if (airframe_id == 3) {
		pos = vec2(-(dp.x+0.048)*sign(dn.z),dp.y+0.013)/0.029;
		facing = abs(dn.z);
	} else if (pack && airframe_id != 13) {
		vec2 anchor = part_origin.zy;
		pos = vec2((dp.z-anchor.x)*sign(dn.x), dp.y-anchor.y);
		pos /= airframe_id == 6 ? 0.03 : (airframe_id < 6 ? 0.026 : 0.046);
		facing = abs(dn.x);
	}
	return race_number(pos)*smoothstep(0.62,0.85,facing);
}

vec3 titanium(float t) {
	return mix(vec3(0.21,0.37,0.45),vec3(0.36,0.33,0.45),0.5+0.5*cos(t*10.5));
}

void apply_finish(vec3 p, vec3 axis, vec3 dp, vec3 dn, float rim, vec3 eye, int tier, vec2 face, float tag,
		inout vec3 col, inout float rough, inout float met, inout float coat,
		inout vec3 glow, inout vec3 n) {
	vec3 q = abs(p);
	float edge = max(min(q.x,q.y),max(min(q.x,q.z),min(q.y,q.z)));
	float lip = smoothstep(0.81,1.0,edge);
	bool pack = finish_zone == 1;
	bool strap = finish_zone == 2;
	bool frame = finish_zone == 3;
	bool duct = finish_zone == 9;
	bool panel = finish_zone == 6 || duct;
	bool bell = finish_zone == 4;
	bool cap = finish_zone == 7;
	int fitting = tag < -40.5 && tag > -46.5 ? int(round(-tag-40.0)) : 0;
	float angle = clamp(abs(dot(eye,axis*sign(p))),0.0,1.0);
	bool studio = finish_id >= 13 && finish_id <= 16;
	vec3 accent = finish_id==13 ? vec3(.25,.44,.92) : (finish_id==14 ?
		vec3(.025,.59,.67) : (finish_id==15 ? vec3(.34,.13,.76) : vec3(.74,.83,.91)));
	if (fitting >= 2) {
		vec2 f = abs(face);
		float lip_mask = smoothstep(0.85,1.0,max(f.x,f.y));
		float stud = length(f-vec2(0.66,0.70));
		float bolt = 1.0-smoothstep(0.07,0.14,stud);
		met = 0.69;
		rough = 0.33;
		coat = 0.12;
		col = vec3(0.054,0.061,0.068);
		if (studio && fitting==2) {
			vec2 xy = face*.50;
			float inner = 1.0 - smoothstep(0.76, 0.94, max(f.x, f.y));
			if (finish_id==13) {
				vec3 neb = cloud(xy * 1.15);
				float st = crisp_stars(xy * 18.0) + 0.35 * crisp_stars(xy * 34.0);
				col = neb * 0.62;
				glow += (neb * 0.56 + vec3(.78,.87,1.) * st * 0.75) * inner;
				rough = .17;
				coat = .78;
				met = .22;
			} else if (finish_id==14) {
				float caust = abs(sin(xy.x*8.5+mist(xy*3.6)*5.5)+cos(xy.y*8.5+mist(xy*2.4)*6.2));
				col = vec3(.003,.038,.052) + vec3(.004,.11,.15) * exp(-10.*caust);
				vec3 jel = medusa(xy * 1.38 - vec2(0.0, 0.16));
				col += jel * 0.25;
				glow += (jel * 0.78 + vec3(.01,.26,.34) * exp(-12.*caust) * 0.45) * inner;
				rough = .15;
				coat = .82;
				met = .18;
			} else if (finish_id==15) {
				vec3 strm = storm(xy * 1.15);
				col = strm * 0.55;
				glow += strm * 0.64 * inner;
				rough = .17;
				coat = .76;
				met = .24;
			} else {
				// Precision dark-slate micro-PCB with silver SMD chips & gold traces under clear glass.
				vec2 pcb = face * vec2(1.0, 1.0);
				float smd_x = stripe(abs(pcb.x) - 0.36, 0.17);
				float smd_y = stripe(fract(pcb.y * 2.0 + 0.5) - 0.5, 0.22);
				float smd = smd_x * smd_y * inner;
				float pad = stripe(abs(abs(pcb.x) - 0.36) - 0.19, 0.032) * smd_y * inner;
				float bus = stripe(abs(pcb.x) - 0.66, 0.028) * inner;
				float trace = stripe(fract((pcb.x + pcb.y * 0.45) * 6.0) - 0.5, 0.022) * inner;
				col = vec3(.032,.048,.056);
				col = mix(col, vec3(.22,.26,.31), smd * 0.85);
				col = mix(col, vec3(.68,.46,.19), clamp(pad + bus + trace * 0.35, 0.0, 1.0));
				rough = .12 + 0.08 * smd;
				coat = .90;
				met = mix(.28, .82, clamp(smd + pad + bus, 0.0, 1.0));
				glow += vec3(.62,.76,.88) * (rim * 0.14 + lip_mask * 0.08);
			}
			col *= 1.0 - lip_mask * 0.58;
			col = mix(col, vec3(.16,.18,.21), bolt);
			col *= 1.0 - stripe(stud - 0.11, 0.025) * 0.78;
			return;
		} else if (studio && fitting >= 3) {
			col = finish_id == 16 ? vec3(.44,.48,.53) : vec3(.042,.048,.056);
			met = finish_id == 16 ? .86 : .74;
			rough = finish_id == 16 ? .25 : .32;
			coat = .18;
			col *= 1.0 - lip_mask * 0.40;
			return;
		} else if (finish_id == 3) {
			col = mix(vec3(0.017),vec3(0.58,0.014,0.19),stripe(face.x,0.28));
		} else if (finish_id == 4) {
			col = mix(vec3(0.49,0.012,0.024),vec3(0.57),lip_mask);
		} else if (finish_id == 6 || finish_id == 7) {
			col = finish_id == 6 ? vec3(0.018,0.021,0.016) : vec3(0.113,0.072,0.043);
			met = 0.0;
			rough = 0.77;
		} else if (finish_id == 9 || finish_id == 12) {
			col = mix(vec3(0.012,0.016,0.024),vec3(0.72,0.44,0.13),stripe(face.x,0.072));
		} else if (finish_id == 10) {
			col = mix(vec3(0.013,0.075,0.33),vec3(0.64,0.72,0.80),stripe(face.x,0.12));
		} else if (finish_id == 8) {
			col = vec3(0.063,0.077,0.067);
			if (fitting == 2) {
				col = mix(vec3(0.008),vec3(0.55,0.34,0.046),hazard(face));
				met = 0.24;
			}
		} else if (finish_id == 11) {
			col = vec3(0.095,0.059,0.044);
			col += vec3(0.13,0.032,0.002)*smoothstep(0.70,0.99,f.x);
		} else if (finish_id == 2) {
			col *= 0.28;
			rough = 0.16;
			coat = 0.55;
		} else if (finish_id == 5) {
			float print = max(stripe(face.x+0.12,0.10),stripe(face.x-0.11,0.036));
			col = mix(vec3(0.69,0.73,0.76),vec3(0.013),print);
			met = 0.0;
			rough = 0.43;
			if (fitting == 3) {
				col = titanium(angle);
				met = 0.72;
				rough = 0.29;
			}
		}
		col *= 1.0-lip_mask*0.42;
		if (fitting == 5) {
			col = finish_id == 9 ? vec3(0.81,0.53,0.19) : vec3(0.53,0.62,0.74);
			met = 0.92;
			rough = 0.26;
		}
		if (fitting == 2 || fitting == 3) {
			col = mix(col,vec3(0.14),bolt);
			col *= 1.0-stripe(stud-0.11,0.025)*0.8;
		}
		if (fitting == 6) { col = vec3(0.015); met = 0.0; rough = 0.82; }
		return;
	}
	if (strap) {
		met = 0.0;
		rough = 0.83;
		coat = 0.0;
	}
	if (frame) {
		rough = max(rough,0.48);
		coat *= 0.23;
	}
	vec2 uv = axis.y > 0.62 ? p.zx : (axis.x > 0.62 ? p.zy : p.xy);
	vec2 plane = dp.xz * 4.0 + dp.y * vec2(0.2, 1.7);
	// One swept path through adjacent plates. Circular surrounds follow the
	// duct shoulder, and the vertical airframe wraps around its own axis.
	bool broad = (panel || frame) && max(part_span.x,max(part_span.y,part_span.z)) > 0.115;
	bool wing = airframe_id == 7 || airframe_id == 8 || airframe_id == 9 || airframe_id == 13;
	float along = dp.z;
	float across = abs(dp.x);
	if (airframe_id == 4) {
		across = dp.y;
		along = length(dp.xz);
	} else if (airframe_id == 3) {
		across = abs(dp.z+0.014);
		along = dp.x+0.056;
	} else if (airframe_id == 6) {
		across = length(dp.xz);
	} else if (airframe_id == 10 || airframe_id == 14) {
		across = abs(dp.x) * 0.76 + abs(dp.z) * 0.36;
	}
	float bend = wing ? along : max(0.0,abs(along)-art_layout.z);
	float lane = across-art_layout.x-art_layout.y*bend;
	float width = art_layout.w;
	if (airframe_id == 9 && dp.z > -0.13) { lane -= 0.079; }
	if (airframe_id == 1 && panel && dp.y > 0.0) {
		// The pack and loom share a slot. Draw a slim piping line along the case.
		lane = dp.y - 0.084 + 0.34*max(0.0,abs(dp.z-0.046)-0.04);
		width = 0.009;
	}
	if (airframe_id == 4 && (finish_id == 6 || finish_id == 12)) {
		along = atan(dp.z,dp.x+0.000001)*0.10361;
	}
	if (duct && (airframe_id == 10 || airframe_id == 14)) {
		// The 3-inch hull exports all four ducts together. Komar has one
		// mesh per ring. Follow the rolled shoulder instead of the wing cut.
		float y = (dp.y-part_origin.y)/max(part_span.y,0.001);
		float rake = airframe_id == 10 ? 0.31 : -0.22;
		lane = (y-rake+0.16*abs(dp.z))*part_span.y;
		width = part_span.y*(airframe_id == 10 ? 0.049 : 0.116);
		along = abs(dp.x)+abs(dp.z)*0.65;
	}
	float sash = stripe(lane,width);
	float thread = stripe(lane+width*1.68,width*0.16);
	float rail = stripe(lane-width*1.28,width*0.14);
	float bevel = smoothstep(0.72,1.0,edge);
	if (studio) {
		// Studio Showcase finishes (Galaxy, Abyss, Violet Storm, Crystal):
		// Keep carbon arms & mechanical housings dark, architectural, and razor-sharp
		// so luminous hero artwork on batteries, wings, canopies, ducts & inlays pops.
		vec2 metric = abs(dn.y)>.57 ? dp.xz : (abs(dn.x)>abs(dn.z) ? dp.zy : dp.xy);
		if (strap) {
			float weave_s = .68 + .16 * cos(740.0 * metric.x) * cos(740.0 * metric.y);
			float piping = smoothstep(0.76, 0.90, max(abs(uv.x), abs(uv.y)));
			col = vec3(.026,.029,.036) * weave_s;
			col = mix(col, accent * 0.28, piping * 0.45);
			rough = 0.84;
			met = 0.0;
			coat = 0.0;
			return;
		}
		if (bell || finish_zone==5 || finish_zone==10) {
			float brush = bell ? (hash(vec2(floor(metric.y*2000.), floor(metric.x*42.))) - 0.5)
				* (1.0 - smoothstep(.35, 1.15, fwidth(metric.y) * 2000.)) : 0.0;
			bool silver_hw = (finish_id == 16);
			bool is_hw = (finish_zone == 10);
			vec3 base_hw;
			if (is_hw) {
				// Gleaming CNC machined aluminum / stainless hardware (motor chamfer rings, locknuts, bolts, standoffs)
				base_hw = silver_hw ? vec3(.62,.66,.72) : vec3(.44,.48,.56);
				met = .92;
				rough = .19;
				coat = .28;
				col = mix(base_hw, accent * .85, rim * .22);
				glow += accent * (.032 * rim);
				return;
			}
			base_hw = silver_hw ? (bell ? vec3(.34,.38,.43) : vec3(.22,.25,.29))
				: (bell ? vec3(.045,.052,.070) : vec3(.024,.029,.038));
			met = silver_hw ? (bell ? .88 : .72) : (bell ? .86 : .58);
			rough = (silver_hw ? (bell ? .22 : .30) : (bell ? .26 : .36)) + .048 * brush;
			coat = silver_hw ? .26 : .22;
			float trim = bell ? stripe(abs(p.y) - .72, .038) : (lip * .24);
			col = mix(base_hw * (.90 + .14 * brush), accent * (silver_hw ? .62 : .42), trim);
			glow += accent * (.042 * rim + (silver_hw ? .020 : .072) * trim);
			return;
		}
		if (frame) {
			// Crisp deep-obsidian 3K 2x2 diagonal twill carbon chassis (sharp at both studio & close-up range)
			vec2 u = mat2(vec2(.849,.529), vec2(-.529,.849)) * metric * 270.0;
			vec2 loc_u = fract(u) - 0.5;
			float warp = step(2.0, mod(floor(u.x) - floor(u.y), 4.0));
			float transverse = mix(loc_u.x, loc_u.y, warp);
			float crown = cos(transverse * 3.14159);
			float aa = 1.0 - smoothstep(.58, 1.55, length(fwidth(u)));
			float weave = mix(.72, (.22 + .88 * crown) * mix(.48, 1.38, warp), aa);
			vec3 carbon_tint = finish_id == 16 ? vec3(.028,.033,.042) : vec3(.021,.025,.033);
			col = carbon_tint * weave;
			met = .20;
			rough = .46 - .09 * weave * aa;
			coat = .14;
			// Crisp anodized bevel rim kiss on dark sculpted 3K carbon edges
			glow += accent * (rim * .048 + thread * .022 * float(broad));
			return;
		}

		// Aspect-preserving local coordinates for hero surfaces (battery, wings, panels, ducts, domes)
		vec2 face_dim = axis.y > 0.62 ? part_span.zx : (axis.x > 0.62 ? part_span.zy : part_span.xy);
		float dim_ref = max(max(face_dim.x, face_dim.y), 0.025);
		vec2 pack_aspect = clamp(face_dim / dim_ref, vec2(0.45), vec2(1.0));
		float scale = max(.085, max(part_span.x, max(part_span.y, part_span.z)));
		vec2 xy;
		if (pack || cap) {
			xy = uv * 0.52 * pack_aspect;
		} else if (wing) {
			xy = vec2(across, along) * vec2(1.65, 1.45);
		} else if (duct) {
			// Clean metric-scale projection on multi-duct cinewhoop (zero radial smear across 4 ducts!)
			if (airframe_id == 10) {
				xy = metric * 6.4;
			} else {
				float d_ang = atan(dp.z, dp.x + 0.00001);
				float d_y = (dp.y - part_origin.y) / max(part_span.y, 0.015);
				xy = vec2(d_ang * 0.34, d_y * 0.58);
			}
		} else if (panel && airframe_id >= 10 && airframe_id <= 12) {
			// Give every flush CNC arm inlay & deck tile its own rich centered artwork patch
			vec2 tile_grid = metric * 7.2;
			vec2 tile_id = floor(tile_grid);
			vec2 tile_uv = (fract(tile_grid) - 0.5) * 0.88;
			xy = tile_uv + vec2(hash(tile_id) - 0.5, hash(tile_id + 13.7) - 0.5) * 0.18;
		} else {
			xy = metric / scale;
		}

		// Clean edge frame / dark clearcoat bevel vignette on enclosed packs & panels
		float border_d = max(abs(uv.x), abs(uv.y));
		float pack_frame = pack ? smoothstep(0.76, 0.96, border_d) : (duct ? smoothstep(0.78, 0.97, abs((dp.y - part_origin.y) / max(part_span.y * 0.5, 0.008))) : 0.0);
		// Metric star coordinates so star density is physically identical across 3" whoops & 2.8m hexes
		vec2 star_coord = (duct && airframe_id != 10) ? vec2(atan(dp.z, dp.x + 0.00001) * 3.8, (dp.y - part_origin.y) * 26.0) : (metric * 22.0);

		float coverage = (pack || cap || wing || duct) ? 1.0 : (panel ? 0.92 : (finish_zone == 8 ? 0.32 : 0.14));
		vec3 ink = vec3(0.0);
		float glow_scale = 0.46;
		if (finish_id == 13) {
			// GALAXY: deep indigo cosmos + rich diagonal violet/cyan nebula + crisp pinpoint stars
			vec2 neb_uv = xy + vec2(0.04 * sin(float(airframe_id)), 0.03);
			ink = cloud(neb_uv * (pack ? 1.15 : 1.0));
			float st = crisp_stars(star_coord) + 0.32 * crisp_stars(star_coord * 1.95 + vec2(7.3, 2.1));
			ink += vec3(.78,.86,1.0) * st * (duct ? 0.42 : 0.68);
			ink *= 1.0 - 0.52 * pack_frame;
			glow_scale = duct ? 0.34 : 0.48;
		} else if (finish_id == 14) {
			// ABYSS: pelagic deep-sea bioluminescence + silky water caustics + undistorted jellyfish
			vec2 w_uv = xy * 3.6;
			float water = mist(w_uv);
			float lace = abs(sin(w_uv.x * 2.4 + water * 6.2) + cos(w_uv.y * 2.5 + water * 5.6));
			float bubbles = crisp_stars(star_coord * 0.85);
			ink = vec3(.002,.024,.042) + vec3(.003,.15,.20) * water * water;
			ink += vec3(.02,.52,.62) * exp(-10.5 * lace) * 0.42 + accent * bubbles * 0.36;
			// Only place jellyfish on faces with clean proportion (never stretched across entire wings/tiny hoods!)
			if (pack && axis.y < 0.55) {
				vec2 m_uv = vec2(uv.x * pack_aspect.x, uv.y * pack_aspect.y) * 1.18 - vec2(0.0, 0.16);
				ink += medusa(m_uv) * 0.88 * (1.0 - pack_frame * 0.7);
			} else if (cap) {
				ink += medusa(uv * 1.05 - vec2(0.0, 0.14)) * 0.72;
			} else if (wing && abs(dn.y) > 0.65) {
				// Clean dorsal aspect-locked jellyfish emblem on aircraft wing center-spine
				vec2 w_emblem = vec2(dp.x, dp.z + 0.05) * 6.4 - vec2(0.0, 0.15);
				float emblem_mask = 1.0 - smoothstep(0.65, 1.05, length(w_emblem));
				ink += medusa(w_emblem) * 0.74 * emblem_mask;
			}
			ink *= 1.0 - 0.48 * pack_frame;
			glow_scale = duct ? 0.23 : 0.39;
		} else if (finish_id == 15) {
			// VIOLET STORM: deep obsidian-violet enamel + high-voltage forked plasma bolts
			vec2 st_uv = xy * (pack ? 1.18 : 1.05);
			ink = storm(st_uv);
			float sparks = crisp_stars(star_coord * 1.05);
			ink += vec3(.78,.28,1.0) * sparks * 0.38;
			ink *= 1.0 - 0.52 * pack_frame;
			glow_scale = duct ? 0.36 : 0.50;
		} else {
			// CRYSTAL: smoked polycarbonate glass enclosure with recessed brushed-nickel cells,
			// precision copper side busbars on batteries, and cool glass Fresnel rim (no tin stripes!).
			vec2 inner_uv = xy;
			if (tier >= 1 && pack) {
				inner_uv += eye.xy * 0.026 * (1.0 - lip);
			}
			if (pack) {
				float cell_pos = inner_uv.y * 6.2;
				float cell_gap = stripe(fract(cell_pos + 0.5) - 0.5, 0.055);
				float cell_shade = 0.55 + 0.45 * cos(fract(cell_pos) * 6.28318);
				vec3 cell_metal = mix(vec3(.12,.145,.18), vec3(.42,.47,.53), cell_shade);
				// Clean vertical copper busbar rails along the pack outer framing edges only
				float bus_rail = stripe(abs(uv.x) - 0.78, 0.048) * (1.0 - smoothstep(0.84, 0.94, abs(uv.y)));
				float pcb_top = axis.y > 0.62 ? 1.0 : 0.0;
				vec3 top_board = mix(vec3(.042,.058,.068), vec3(.28,.33,.39),
					stripe(fract(uv.x * 3.0) - 0.5, 0.22) * stripe(fract(uv.y * 4.0) - 0.5, 0.20));
				vec3 inside = mix(cell_metal * (1.0 - 0.72 * cell_gap), top_board, pcb_top);
				inside = mix(inside, vec3(.68,.35,.13), bus_rail * (1.0 - pcb_top));
				// Smoked glass shell tint + frosted chamfer border
				ink = mix(inside, vec3(.06,.08,.105), 0.28 + 0.42 * pack_frame);
				ink += vec3(.42,.52,.62) * (rim * 0.38 + lip * 0.14);
			} else if (cap) {
				// Smoked glass dome with recessed copper helical coil inside
				float coil = stripe(fract(uv.y * 5.0) - 0.5, 0.18) * (1.0 - smoothstep(0.45, 0.75, abs(uv.x)));
				ink = mix(vec3(.07,.09,.12), vec3(.72,.38,.15), coil);
				ink += vec3(.46,.58,.68) * rim * 0.42;
			} else if (panel && !duct && airframe_id >= 10 && airframe_id <= 12) {
				// Recessed dark-slate micro-PCB arm & deck inlays with silver SMD chips & gold traces
				vec2 pcb = metric * 14.0;
				vec2 cell = fract(pcb) - 0.5;
				float smd = (1.0 - smoothstep(0.18, 0.24, abs(cell.x))) * (1.0 - smoothstep(0.14, 0.20, abs(cell.y)));
				float pad = (1.0 - smoothstep(0.24, 0.30, abs(cell.x))) * (1.0 - smoothstep(0.12, 0.17, abs(cell.y))) * (1.0 - smd);
				float trace = stripe(fract((pcb.x + pcb.y * 0.5) * 2.0) - 0.5, 0.045);
				ink = vec3(.032,.048,.058);
				ink = mix(ink, vec3(.28,.33,.39), smd * 0.88);
				ink = mix(ink, vec3(.72,.48,.20), clamp(pad * 0.92 + trace * 0.28, 0.0, 1.0));
				ink += vec3(.52,.64,.76) * (rim * 0.32 + lip * 0.12);
			} else if (duct) {
				// Seamless periodic frosted crystal duct (zero atan wrap seam!)
				float d_ang = atan(dp.z, dp.x + 0.00001);
				float d_y = (dp.y - part_origin.y) / max(part_span.y, 0.015);
				float rib = 0.24 * pow(0.5 + 0.5 * cos(d_ang * 12.0), 6.0) + 0.18 * stripe(fract(d_y * 3.0) - 0.5, 0.04);
				ink = mix(vec3(.075,.095,.122), vec3(.24,.29,.35), clamp(0.34 + rib, 0.0, 1.0));
				ink = mix(ink, vec3(.035,.045,.058), pack_frame * 0.65);
				ink += vec3(.48,.58,.68) * (rim * 0.34 + lip * 0.12);
			} else {
				// Frosted smoked crystal panels, ducts & wings: dark architectural glass with subtle inner ribs
				float rib = stripe(fract(xy.x * 4.5) - 0.5, 0.032) * 0.35 + stripe(fract(xy.y * 4.5) - 0.5, 0.025) * 0.20;
				float micro_seam = max(sash * 0.28, thread * 0.55);
				ink = mix(vec3(.075,.095,.122), vec3(.24,.29,.35), clamp(0.32 + rib + micro_seam * 0.5, 0.0, 1.0));
				ink = mix(ink, vec3(.035,.045,.058), pack_frame * 0.65);
				ink += vec3(.48,.58,.68) * (rim * 0.34 + lip * 0.12);
			}
			glow_scale = 0.0;
		}

		float weight = clamp(coverage * (1.0 - 0.16 * bevel), 0.0, 1.0);
		if (finish_id == 16) {
			col = mix(col, ink, weight);
			rough = mix(rough, pack ? .11 + .06 * pack_frame : .14 + .08 * lip, weight);
			met = mix(met, pack ? .48 : .36, weight);
			coat = mix(coat, .90, weight);
			glow += vec3(.62,.74,.86) * (rim * 0.13 + pack_frame * 0.04) * weight;
		} else {
			col = mix(col, ink * 0.56 + vec3(.006,.009,.015), weight);
			rough = mix(rough, .26 + .075 * max(lip, pack_frame), weight);
			met = mix(met, .22, weight);
			coat = mix(coat, .45, weight);
			glow += ink * glow_scale * weight + accent * (rim * .068 + thread * .032);
		}
		return;
	}
	if (broad) {
		col *= 0.84+0.16*smoothstep(-0.25,0.24,dp.y-dp.z+dp.x*0.13);
	}
	if (finish_id == 1) {
		// Continuous oblique cut through the volume, including corners and zero-UV faces.
		vec2 cut = vec2(p.z*0.29 + p.x*0.19, p.y*0.29 - p.x*0.12 + p.z*0.04) + 0.5;
		if (tier == 2) {
			cut += eye.xy * 0.012 * (1.0-lip);
		}
		vec4 ice = texture(finish_mask, cut);
		vec2 coords = pack ? cut * 3.7 : (plane + dp.xy*2.1) * 2.6;
		float grain = texture(finish_mask,coords).b;
		grain = mix(grain,texture(finish_mask,dp.xy*7.0-dp.zy*3.0).b,0.38);
		float frost = smoothstep(0.36,0.91,grain + lip*0.44);
		if (tier > 0) {
			vec2 ripple = vec2(grain,texture(finish_mask,coords+0.42).b)-0.5;
			n = normalize(n + vec3(ripple,0.0) * (0.09 + 0.19*frost));
		}
		vec3 milk = vec3(0.48,0.79,0.92);
		if (broad) {
			float fracture = texture(finish_mask,plane*0.64).r;
			col = mix(col,vec3(0.012,0.19,0.34),0.24+0.32*sash);
			col += vec3(0.06,0.26,0.32)*(rim+fracture+thread*0.44);
			rough = 0.19+grain*0.085;
			coat = 0.37;
		}
		if (pack) {
			float rind = smoothstep(0.73,1.11,edge + (grain-0.5)*0.34);
			float core = ice.r + ice.g*0.18;
			col = col*(0.42 + ice.b*0.84) + vec3(0.012,0.12,0.21)*(grain*grain + rim);
			col *= 1.0 - smoothstep(0.16,0.4,ice.g)*0.56;
			col += vec3(0.08,0.55,0.84)*core;
			glow += (vec3(0.11,0.57,0.82)*ice.r + vec3(0.01,0.19,0.37)*ice.g)*(1.0-rind*0.82);
			frost = clamp(rind*(0.16+frost*0.54)+frost*0.025,0.0,1.0);
			rough = 0.12+grain*0.13;
			met = 0.0;
			coat = 0.46;
		} else if (strap) {
			frost *= 0.14;
			rough = 0.83;
		} else if (finish_zone == 4) {
			frost *= 0.48 * smoothstep(0.69,1.0,q.y);
		} else {
			float exposed = max(lip, rim*0.78);
			frost *= (panel ? 0.06 : 0.025) + exposed*0.12;
			col += vec3(0.02,0.075,0.12)*exposed;
		}
		col = mix(col,milk,frost);
		met *= 1.0-frost;
		coat *= 1.0-frost;
		rough = mix(rough,0.58+grain*0.21,frost);
	} else if (finish_id == 2) {
		if (pack || cap || fitting == 1) {
			rough = 0.34 + 0.065*lip;
			met = 0.37;
			coat = 0.18;
			col += vec3(0.009,0.012,0.015)*(rim+0.65);
			// Grazing faces catch more ambient light than the recessed seams.
			col += vec3(0.038,0.042,0.048)*(1.0-clamp(angle,0.0,1.0));
		} else if (frame) {
			rough = 0.52;
		} else if (panel || bell) {
			rough = 0.39;
			met = 0.54;
		}
		if (broad) {
			col += vec3(0.018,0.022,0.027)*(sash+bevel*0.34);
			rough = mix(rough,0.26,thread);
		}
	} else if (finish_id == 3 && pack) {
		float path = abs(uv.y)+0.46*max(0.0,uv.x+0.13)-0.49;
		float trace = stripe(path,0.036)*stripe(uv.x,0.80);
		float screen = stripe(uv.x,0.23)*stripe(uv.y,0.18);
		float pixels = screen*stripe(fract(uv.x*10.0)-0.5,0.29)*stripe(uv.y,0.092);
		col *= 1.0-0.86*max(screen,stripe(path,0.078));
		glow += vec3(0.0,0.49,0.61)*trace+vec3(1.0,0.014,0.30)*pixels;
		rough = 0.27;
	} else if (finish_id == 3 && (panel || frame)) {
		if (broad) {
			float trace = stripe(lane,width*0.26);
			float tip = thread*smoothstep(-0.045,0.03,along);
			col = mix(col,vec3(0.01,0.24,0.26),trace);
			glow += vec3(0.0,0.37,0.44)*trace + vec3(0.54,0.008,0.12)*tip;
		}
	} else if (finish_id == 4 && (pack || panel || frame || (strap && airframe_id == 3))) {
		float paint = broad ? max(sash,thread) : 0.0;
		if (panel && airframe_id == 1 && dp.y > -0.025) { paint = 0.0; }
		if (pack || panel || strap) { paint = max(paint,race_mark(dp,dn,pack,panel)); }
		if (panel || pack) { col *= vec3(0.86,0.59,0.53); }
		if (broad && airframe_id != 1) { col *= 1.0-0.72*rail; }
		col = mix(col,vec3(0.86,0.88,0.91),paint);
		coat = frame || strap ? 0.09 : 0.29;
		rough = max(rough,0.235);
	} else if (finish_id == 5 && !strap) {
		bool cheek = finish_zone == 5 && (axis.x > 0.72 && dp.z < -0.10);
		if (bell || cheek || (cap && q.y < 0.16)) {
			col = mix(col,titanium(angle + p.y*0.15),tier == 0 ? 0.62 : 0.85);
			rough = 0.26;
			met = 0.76;
			coat = 0.4;
		} else {
			met = 0.0;
			rough = 0.53;
			coat = 0.08;
			col *= wing ? 0.64 : 0.76;
			if (broad) {
				col = mix(col, vec3(0.038,0.055,0.074),max(thread,rail)*0.88);
				col *= 1.0-0.19*sash;
			}
			if (pack) {
				float inset = max(abs(uv.x),abs(uv.y)+0.22*max(0.0,abs(uv.x)-0.46));
				float seam = stripe(inset-0.88,0.016);
				float slant = uv.x - uv.y*0.24;
				float vent = stripe(fract(slant*13.0)-0.5,0.16)*stripe(uv.x+0.04,0.19)*stripe(uv.y-0.54,0.075);
				float mark = stripe(uv.y+0.55+0.26*max(0.0,slant),0.016)*stripe(uv.x,0.27);
				col = mix(col*0.84,vec3(0.009,0.014,0.02),max(seam,max(vent,mark)));
			}
		}
	} else if (finish_id == 6 && (pack || broad)) {
		// Stylised fern spine and paired leaves, cut into olive satin.
		if (pack) {
			lane = dp.y-part_origin.y;
			width = 0.014;
			along = dp.x+dp.z;
		}
		float leaf = abs(fract(along*18.0 + abs(lane)*10.0)-0.5);
		float sprig = stripe(leaf,0.16)*stripe(lane,width*2.4);
		col = mix(col,vec3(0.017,0.037,0.02),sprig*0.84);
		col = mix(col,vec3(0.25,0.29,0.12),stripe(lane,width*0.14)*0.66);
		rough = 0.72 + sprig*0.08;
	} else if (finish_id == 7 && (pack || panel || frame)) {
		float dust = texture(finish_mask,plane*12.0).b;
		col *= 0.87+0.23*dust;
		if (broad) {
			col = mix(col,vec3(0.28,0.135,0.055),max(sash*0.62,thread));
			met = mix(met,0.72,thread);
		}
		if (pack) {
			float plate = stripe(uv.x,0.24)*stripe(uv.y+0.13,0.23);
			col = mix(col,vec3(0.031,0.023,0.015)+0.23*stripe(uv.y+0.11,0.021),plate);
		}
		rough = 0.65+0.18*dust;
	} else if (finish_id == 8) {
		if (pack) {
			vec2 sample_p = uv*vec2(0.59,0.28)+0.53;
			if (tier > 0) { sample_p += eye.xy*0.035*(1.0-lip); }
			vec4 liquid = texture(finish_mask,sample_p);
			float depth = (1.0-smoothstep(0.16,0.93,max(abs(uv.y),abs(uv.x))))*(1.0-lip);
			float bubbles = smoothstep(0.68,0.84,liquid.b);
			float core = depth*(0.20+1.55*liquid.b*liquid.b+0.20*liquid.g);
			glow += col*(core*0.63+bubbles*depth*0.82)+vec3(0.038,0.21,0.009)*core*core;
			col = col*(0.05+0.28*depth)+vec3(0.013,0.034,0.015);
			rough = 0.16+0.10*liquid.b;
			met = 0.0;
			coat = 0.75;
		} else if (cap) {
			col = mix(col,vec3(0.60,0.39,0.055),hazard(uv)*stripe(p.y,0.55));
		} else if (broad) {
			float conduit = max(stripe(lane,width*0.34),rail*0.48);
			col += vec3(0.04,0.36,0.016)*conduit;
			glow += vec3(0.05,0.33,0.012)*conduit;
			met = 0.6;
		}
	} else if (finish_id == 9 && (bell || finish_zone == 5)) {
		float groove = stripe(abs(p.y)-0.65,0.071);
		col = mix(col,vec3(0.78,0.48,0.14),groove);
		met = 0.9;
		rough = 0.29;
	} else if (finish_id == 9 && (pack || frame || panel)) {
		float etch = pack ? stripe(abs(uv.y)+max(abs(uv.x)-0.58,0.0)*0.65-0.71,0.013) : 0.0;
		float contour = texture(finish_mask,uv*0.25+0.5).b;
		float gold = max(lip*0.065,etch);
		if (broad) {
			float flute = stripe(lane+0.68*width*sin(along*47.0),width*0.115);
			gold = max(gold,max(flute,max(thread,rail)));
		}
		if (pack) { gold += stripe(fract(contour*5.0)-0.5,0.044)*0.32; }
		col = mix(col,vec3(0.92,0.48,0.105),gold);
		met = mix(met,0.94,gold);
		rough = mix(rough,0.29,gold);
	} else if (finish_id == 10 && (pack || frame || panel)) {
		if (pack) { col *= 0.40+0.81*smoothstep(-0.75,0.82,uv.x+0.32*uv.y); }
		float silver = broad ? max(thread,rail*0.78) : lip*0.19;
		if (broad) { col = mix(col,vec3(0.007,0.094,0.49),sash*0.68); }
		col = mix(col,vec3(0.58,0.69,0.8),silver);
		met = 0.72;
		rough = 0.27;
	} else if (finish_id == 11) {
		if (pack) {
			float heat = 1.0-smoothstep(0.31,0.86,max(abs(uv.x),abs(uv.y)));
			float slot = axis.y > 0.62 ? stripe(fract(uv.y*3.0)-0.5,0.18) : 1.0;
			float core = heat*slot*(0.73+0.56*texture(finish_mask,uv*0.37).b);
			glow += col*core*1.45+vec3(0.8,0.34,0.05)*core*core;
			col = vec3(0.066,0.026,0.017)+col*core*0.39;
			rough = 0.43;
		} else if (broad) {
			vec4 rock = texture(finish_mask,plane*0.92+dp.xy*0.48);
			float patch = smoothstep(0.32,0.63,rock.b)*(0.21+0.79*stripe(lane,0.085));
			float heat = (1.0-smoothstep(0.012,0.068,rock.a))*patch;
			if (duct) { heat *= 0.36+0.53*smoothstep(0.26,0.69,rock.b); }
			col *= 0.55+0.76*rock.b;
			col += vec3(0.24,0.054,0.008)*max(rail*0.68,heat);
			glow += vec3(1.4,0.23,0.008)*heat;
			rough = 0.71-0.25*rock.b;
		} else if (cap) {
			glow += vec3(1.15,0.28,0.018)*stripe(p.y,0.063);
		} else if (bell) {
			col += vec3(0.117,0.041,0.013)*smoothstep(0.18,0.95,q.y);
		}
	} else if (finish_id == 12 && bell) {
		col = mix(col,vec3(0.94,0.56,0.015),stripe(p.y+0.54,0.084));
	} else if (finish_id == 12 && (broad || strap || pack)) {
		float band = broad ? lane : (strap ? 0.0 : p.y*0.05);
		if (duct && airframe_id == 14) {
			col = mix(col,vec3(0.94,0.56,0.012),sash*0.86);
			return;
		}
		float scale = broad ? width*1.55 : 0.015;
		float repeat_axis = strap ? dp.x+dp.y : (broad ? along+dp.y : dp.z+dp.x);
		if (airframe_id == 4) { repeat_axis = along; }
		vec2 tile = vec2(repeat_axis,band)/scale;
		float d = abs(fract(tile.x)-0.5)+abs(tile.y);
		float stitch = max(stripe(d-0.375,0.062),stripe(d,0.116));
		float stitch_edge = stripe(abs(tile.y)-0.54,0.04);
		if (broad) { col = mix(col,vec3(0.008,0.048,0.265),stripe(tile.y,0.61)*0.72); }
		if (!broad && pack && (airframe_id == 14 || airframe_id == 15)) {
			stitch *= smoothstep(0.6,0.9,abs(dn.z));
			stitch_edge = 0.0;
		}
		float motif = max(stitch,stitch_edge);
		if (airframe_id == 13 && broad) { motif *= smoothstep(-0.28,-0.22,dp.z); }
		col = mix(col,vec3(0.96,0.61,0.018),motif);
	}
	if (airframe_id >= 10 && airframe_id <= 12) {
		// Keep textile, machined parts and painted laminate distinct under the print.
		if (finish_zone == 8) {
			col = mix(vec3(.015,.019,.025), col, .61);
			rough = max(.43, rough);
			coat *= .18;
			met *= .24;
			glow *= .38;
		} else if (frame || panel || pack) {
			col = col * (panel ? .78 : .92) + vec3(.006,.008,.011);
			rough = max(rough,frame ? .43 : .32);
			coat *= .56;
			if (pack) {
				float seam = stripe(abs(p.z)-.84,.014);
				col *= 1.-.42*seam;
				rough += .09*seam;
			}
		} else if (bell || finish_zone == 5) {
			rough = max(.32,rough);
			coat *= .34;
			col += vec3(.012,.014,.016);
		}
	}
}
