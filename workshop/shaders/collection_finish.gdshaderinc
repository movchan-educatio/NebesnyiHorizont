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

void apply_finish(vec3 p, vec3 axis, vec3 dp, float rim, vec3 eye, int tier,
		inout vec3 col, inout float rough, inout float met, inout float coat,
		inout vec3 glow, inout vec3 n) {
	vec3 q = abs(p);
	float edge = max(min(q.x,q.y),max(min(q.x,q.z),min(q.y,q.z)));
	float lip = smoothstep(0.81,1.0,edge);
	bool pack = finish_zone == 1;
	bool strap = finish_zone == 2;
	bool frame = finish_zone == 3;
	bool panel = finish_zone == 6;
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
		col += vec3(0.014,0.017,0.022)*(rim+lip*0.36);
		if (frame || pack) { rough = 0.42 - 0.08*lip; }
	} else if (finish_id == 3 && (pack || panel || frame)) {
		float line = stripe(abs(dp.x) + max(0.0, abs(dp.z)-0.08)*0.32 - 0.052,0.002);
		glow += vec3(0.0,0.52,0.62)*line;
		col = mix(col,vec3(0.01,0.56,0.63),lip*0.44);
	} else if (finish_id == 4 && pack) {
		float slash = uv.x+0.36*uv.y+0.42;
		col = mix(col,vec3(0.87),max(stripe(slash,0.105),stripe(slash-0.18,0.018)));
		coat = 0.72;
	} else if (finish_id == 5 && (pack || panel)) {
		col = mix(col,vec3(0.96,0.17,0.018),stripe(uv.x-0.78,0.03));
		rough = 0.59;
		coat = 0.03;
	} else if (finish_id == 6 && (pack || panel)) {
		col *= 0.65 + 0.5*smoothstep(0.26,0.71,texture(finish_mask,plane*3.0).b);
		rough = 0.79;
	} else if (finish_id == 7 && (pack || panel || frame)) {
		float dust = texture(finish_mask,plane*12.0).b;
		col *= 0.81+0.34*dust;
		rough = 0.65+0.18*dust;
	} else if (finish_id == 8 && (pack || panel)) {
		col = mix(col,vec3(0.45,0.92,0.012),lip*0.55);
		glow += vec3(0.1,0.25,0.004)*rim;
		coat = 0.68;
	} else if (finish_id == 9 && (pack || frame || panel)) {
		float etch = pack ? stripe(abs(uv.y)+max(abs(uv.x)-0.58,0.0)*0.65-0.71,0.013) : 0.0;
		float gold = max(lip*0.66,etch);
		col = mix(col,vec3(0.92,0.48,0.105),gold);
		met = mix(met,0.94,gold);
		rough = mix(rough,0.29,gold);
	} else if (finish_id == 10 && (pack || frame || panel)) {
		col = mix(col,vec3(0.58,0.69,0.8),lip*0.68);
		met = 0.72;
		rough = 0.27;
	} else if (finish_id == 11 && (pack || frame || panel)) {
		vec4 rock = texture(finish_mask,(dp.xz+dp.yy*vec2(0.43,0.81))*2.35);
		float heat = (1.0-smoothstep(0.0,0.054,rock.a))*smoothstep(0.19,0.63,rock.b);
		col = col*(0.32+0.68*rock.b) + vec3(0.34,0.014,0.002)*heat;
		glow += vec3(1.48,0.08+0.5*heat*heat,0.002)*heat;
		rough = 0.88-0.56*rock.b;
		coat = 0.08;
	} else if (finish_id == 12 && (strap || pack || panel)) {
		vec2 tile = strap ? vec2(dp.x+dp.y,dp.z)*24.0 : uv*vec2(3.0,1.5);
		vec2 diamond = abs(fract(tile)-0.5);
		float d = diamond.x+diamond.y;
		float thread = max(stripe(d-0.34,0.048),stripe(d,0.11));
		if (!strap) { thread *= stripe(uv.y,0.33); }
		col = mix(col,vec3(0.98,0.57,0.028),thread);
	}
}
