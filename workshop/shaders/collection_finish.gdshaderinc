// Indexed by DroneConfiguration.FINISHES. Zones: pack, textile, frame, bell,
// cage, painted panels and fittings. Coordinates stay attached to the moving mesh.
uniform int finish_id = 0;
uniform int finish_zone = 0;
uniform sampler2D finish_mask : filter_linear_mipmap, repeat_enable;
uniform vec3 part_center;
uniform vec3 part_extent = vec3(1.0);
uniform sampler2D source_ao_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 source_ao_channel = vec4(0.0);
uniform vec4 source_rough_channel = vec4(0.0,1.0,0.0,0.0);

float stripe(float d, float width) {
	float aa = max(fwidth(d), 0.002);
	return 1.0 - smoothstep(width-aa, width+aa, abs(d));
}

float hazard(vec2 p) {
	float d = (p.x+p.y*0.64)*1.80;
	return stripe(fract(d)-0.5,0.24);
}

float race_number(vec2 uv) {
	// One continuous graphic on each side of the case, facing the spectator.
	vec2 digit = vec2((uv.x-sign(uv.x)*0.142)*8.8,uv.y*2.45);
	float top = stripe(digit.y-0.78,0.19)*stripe(digit.x,0.93);
	float stem = stripe(digit.x-0.70*digit.y-0.09,0.245)*stripe(digit.y+0.12,0.79);
	return max(top,stem);
}

vec3 titanium(float t) {
	return mix(vec3(0.105,0.44,0.51),vec3(0.32,0.17,0.52),0.5+0.5*cos(t*10.5));
}

void apply_finish(vec3 p, vec3 axis, vec3 dp, float rim, vec3 eye, int tier, vec2 face, float tag,
		inout vec3 col, inout float rough, inout float met, inout float coat,
		inout vec3 glow, inout vec3 n) {
	vec3 q = abs(p);
	float edge = max(min(q.x,q.y),max(min(q.x,q.z),min(q.y,q.z)));
	float lip = smoothstep(0.81,1.0,edge);
	bool pack = finish_zone == 1;
	bool strap = finish_zone == 2;
	bool frame = finish_zone == 3;
	bool panel = finish_zone == 6;
	bool bell = finish_zone == 4;
	bool cap = finish_zone == 7;
	int fitting = tag < -40.5 && tag > -46.5 ? int(round(-tag-40.0)) : 0;
	float angle = clamp(abs(dot(eye,axis*sign(p))),0.0,1.0);
	if (fitting >= 2) {
		vec2 f = abs(face);
		float lip_mask = smoothstep(0.85,1.0,max(f.x,f.y));
		float stud = length(f-vec2(0.66,0.70));
		float bolt = 1.0-smoothstep(0.07,0.14,stud);
		met = 0.69;
		rough = 0.33;
		coat = 0.12;
		col = vec3(0.054,0.061,0.068);
		if (finish_id == 3) {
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
		vec3 milk = vec3(0.66,0.86,0.94);
		if (pack) {
			float rind = smoothstep(0.73,1.11,edge + (grain-0.5)*0.34);
			float core = ice.r + ice.g*0.18;
			col = col*(0.42 + ice.b*0.84) + vec3(0.012,0.12,0.21)*(grain*grain + rim);
			col *= 1.0 - smoothstep(0.16,0.4,ice.g)*0.56;
			col += vec3(0.08,0.55,0.84)*core;
			glow += (vec3(0.22,1.12,1.45)*ice.r + vec3(0.01,0.19,0.37)*ice.g)*(1.0-rind*0.82);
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
			frost *= (panel ? 0.19 : 0.039) + exposed*0.24;
			col += vec3(0.02,0.075,0.12)*exposed;
		}
		col = mix(col,milk,frost);
		met *= 1.0-frost;
		coat *= 1.0-frost;
		rough = mix(rough,0.58+grain*0.21,frost);
	} else if (finish_id == 2) {
		if (pack || cap || fitting == 1) {
			rough = 0.145 + 0.065*lip;
			met = 0.37;
			coat = 0.64;
			col += vec3(0.009,0.012,0.015)*(rim+0.65);
			// Grazing faces catch more ambient light than the recessed seams.
			col += vec3(0.038,0.042,0.048)*(1.0-clamp(angle,0.0,1.0));
		} else if (frame) {
			rough = 0.52;
		} else if (panel || bell) {
			rough = 0.31;
			met = 0.77;
		}
	} else if (finish_id == 3 && pack) {
		float path = abs(uv.y)+0.46*max(0.0,uv.x+0.13)-0.49;
		float trace = stripe(path,0.036)*stripe(uv.x,0.80);
		float screen = stripe(uv.x,0.23)*stripe(uv.y,0.18);
		float pixels = screen*stripe(fract(uv.x*10.0)-0.5,0.29)*stripe(uv.y,0.092);
		col *= 1.0-0.86*max(screen,stripe(path,0.078));
		glow += vec3(0.0,0.85,1.04)*trace+vec3(1.0,0.014,0.30)*pixels;
		rough = 0.27;
	} else if (finish_id == 3 && (panel || frame)) {
		float line = stripe(abs(dp.x) + max(0.0, abs(dp.z)-0.08)*0.32 - 0.052,0.002);
		glow += vec3(0.0,0.52,0.62)*line;
		col = mix(col,vec3(0.01,0.56,0.63),lip*0.44);
	} else if (finish_id == 4 && pack) {
		vec2 badge = vec2(uv.x*(axis.x > 0.62 ? sign(p.x) : -1.0),uv.y);
		float slash = badge.x+0.19*badge.y+0.72;
		float paint = max(stripe(slash,0.084),stripe(slash-0.14,0.018));
		if (axis.x > 0.75) { paint = max(paint,race_number(badge)); }
		col = mix(col,vec3(0.87),paint);
		coat = 0.72;
	} else if (finish_id == 5 && !strap) {
		bool cheek = finish_zone == 5 && (axis.x > 0.72 && dp.z < -0.10);
		if (bell || cheek || (cap && q.y < 0.16)) {
			col = mix(col,titanium(angle + p.y*0.15),tier == 0 ? 0.62 : 0.85);
			rough = 0.26;
			met = 0.76;
			coat = 0.4;
		} else {
			met = 0.0;
			rough = 0.39;
			coat = 0.20;
			col *= 0.75;
			if (pack) {
				float inset = max(abs(uv.x),abs(uv.y)+0.22*max(0.0,abs(uv.x)-0.46));
				float seam = stripe(inset-0.88,0.016);
				float slant = uv.x - uv.y*0.24;
				float vent = stripe(fract(slant*13.0)-0.5,0.16)*stripe(uv.x+0.04,0.19)*stripe(uv.y-0.54,0.075);
				float mark = stripe(uv.y+0.55+0.26*max(0.0,slant),0.016)*stripe(uv.x,0.27);
				col = mix(col*0.84,vec3(0.009,0.014,0.02),max(seam,max(vent,mark)));
			}
		}
	} else if (finish_id == 6 && (pack || panel)) {
		float patch_mask = texture(finish_mask,plane*2.7+dp.yy*1.48).b;
		col = mix(col,vec3(0.013,0.029,0.016),smoothstep(0.46,0.57,patch_mask)*0.78);
		rough = 0.79;
	} else if (finish_id == 7 && (pack || panel || frame)) {
		float dust = texture(finish_mask,plane*12.0).b;
		col *= 0.81+0.34*dust;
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
			glow += col*(core*1.1+bubbles*depth*1.65)+vec3(0.038,0.21,0.009)*core*core;
			col = col*(0.05+0.28*depth)+vec3(0.013,0.034,0.015);
			rough = 0.16+0.10*liquid.b;
			met = 0.0;
			coat = 0.75;
		} else if (cap) {
			col = mix(col,vec3(0.60,0.39,0.055),hazard(uv)*stripe(p.y,0.55));
		} else if (frame) {
			float conduit = stripe(abs(dp.x)-abs(dp.z)-0.011,0.003)*smoothstep(0.09,0.13,abs(dp.x));
			conduit *= 1.0-smoothstep(0.236,0.27,abs(dp.x));
			col += vec3(0.01,0.32,0.022)*conduit;
			glow += vec3(0.012,0.42,0.021)*conduit;
		}
	} else if (finish_id == 9 && (bell || finish_zone == 5)) {
		float groove = stripe(abs(p.y)-0.65,0.071);
		col = mix(col,vec3(0.78,0.48,0.14),groove);
		met = 0.9;
		rough = 0.29;
	} else if (finish_id == 9 && (pack || frame || panel)) {
		float etch = pack ? stripe(abs(uv.y)+max(abs(uv.x)-0.58,0.0)*0.65-0.71,0.013) : 0.0;
		float contour = texture(finish_mask,uv*0.25+0.5).b;
		float gold = max(lip*0.25,etch);
		if (pack) { gold += stripe(fract(contour*5.0)-0.5,0.044)*0.32; }
		col = mix(col,vec3(0.92,0.48,0.105),gold);
		met = mix(met,0.94,gold);
		rough = mix(rough,0.29,gold);
	} else if (finish_id == 10 && (pack || frame || panel)) {
		if (pack) { col *= 0.40+0.81*smoothstep(-0.75,0.82,uv.x+0.32*uv.y); }
		col = mix(col,vec3(0.58,0.69,0.8),lip*0.48);
		met = 0.72;
		rough = 0.27;
	} else if (finish_id == 11) {
		if (pack) {
			float heat = 1.0-smoothstep(0.31,0.86,max(abs(uv.x),abs(uv.y)));
			float slot = axis.y > 0.62 ? stripe(fract(uv.y*3.0)-0.5,0.18) : 1.0;
			float core = heat*slot*(0.73+0.56*texture(finish_mask,uv*0.37).b);
			glow += col*core*2.9+vec3(1.25,0.68,0.105)*core*core;
			col = vec3(0.066,0.026,0.017)+col*core*0.39;
			rough = 0.43;
		} else if (frame) {
			vec4 rock = texture(finish_mask,(dp.xz+dp.yy*vec2(0.43,0.81))*2.35);
			float patch = smoothstep(0.14,0.19,length(dp.xz))*smoothstep(0.33,0.61,rock.b);
			patch *= 1.0-smoothstep(0.34,0.40,length(dp.xz));
			float heat = (1.0-smoothstep(0.0,0.042,rock.a))*patch;
			col *= 0.54+0.64*rock.b;
			glow += vec3(0.45,0.031,0.004)*patch*(1.0-smoothstep(0.0,0.075,rock.a));
			glow += vec3(1.54,0.36,0.015)*heat;
			rough = 0.65-0.27*rock.b;
		} else if (cap) {
			glow += vec3(1.15,0.28,0.018)*stripe(p.y,0.063);
		} else if (bell) {
			col += vec3(0.117,0.041,0.013)*smoothstep(0.18,0.95,q.y);
		}
	} else if (finish_id == 12 && bell) {
		col = mix(col,vec3(0.94,0.56,0.015),stripe(p.y+0.54,0.084));
	} else if (finish_id == 12 && (strap || pack || panel)) {
		vec2 tile = strap ? vec2(dp.x+dp.y,dp.z)*24.0 : uv*vec2(3.0,1.5);
		vec2 diamond = abs(fract(tile)-0.5);
		float d = diamond.x+diamond.y;
		float thread = max(stripe(d-0.34,0.048),stripe(d,0.11));
		if (!strap) { thread *= stripe(uv.y,0.24)*stripe(uv.x,0.85); }
		col = mix(col,vec3(0.98,0.57,0.028),thread);
	}
}
