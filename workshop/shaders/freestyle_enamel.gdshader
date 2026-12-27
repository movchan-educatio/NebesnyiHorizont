shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

// The same scale on every panel, independent of imported UV islands.
uniform int edition;
uniform bool studio_five = false;
uniform int surface_kind; // 0 enamel, 1 wrap, 2 carbon, 3 textile, 4 satin, 5 trim, 6 curved shells
uniform vec3 accent : source_color;
uniform vec3 center;
uniform vec3 extent;
varying vec3 pos;
varying vec3 axis;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = MODEL_NORMAL_MATRIX * NORMAL;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x),
		mix(hash(i+vec2(0,1)), hash(i+1.0), f.x), f.y);
}

float clouds(vec2 p) {
	float sum = 0.0;
	float weight = 0.52;
	for (int i=0; i<5; i++) {
		sum += noise2(p)*weight;
		p = mat2(vec2(1.66,1.22),vec2(-1.22,1.66))*p + 4.93;
		weight *= 0.50;
	}
	return sum;
}

float stars(vec2 uv) {
	vec2 i = floor(uv);
	vec2 d = fract(uv)-.18-.64*vec2(hash(i),hash(i+2.0));
	float size = max(length(fwidth(uv))*.42, .035);
	return smoothstep(.70,1.0,hash(i+11.0)) * (1.0-smoothstep(0.,size+.06,length(d)))
		* min(1., .16/size);
}

// Umbrella, luminous radial ribs, scalloped skirt and trailing filaments.
vec3 medusa(vec2 p) {
	p.x += p.y*.21;
	float t = max(0.,-p.y);
	float skirt = p.y + .032*cos(21.*p.x);
	float r = length(p*vec2(1.,1.26));
	float cap = (1.-smoothstep(.405,.428,r))*smoothstep(-.045,.0,skirt);
	float rib = pow(.5+.5*cos(13.*atan(p.y+.11,p.x)),6.);
	float edge = abs(r-.404);
	float line = exp(-62.*edge)*smoothstep(-.04,.02,skirt);
	line += exp(-68.*abs(skirt))*(1.-smoothstep(.35,.43,abs(p.x)));
	float tendril = 0.;
	for(int k=-3;k<=3;k++) {
		float f = float(k);
		float dx = p.x-.093*f-.045*sin(13.*t+f*1.7)-.08*t*sin(f+5.*t);
		float fade = smoothstep(-.05,.06,-p.y)*(1.-smoothstep(.3,.91-.08*abs(f),t));
		tendril += fade*exp(-94.*abs(dx));
	}
	return vec3(.18,.98,1.)*(cap*(.24+.32*rib)+.60*tendril)
		+ vec3(.66,.86,1.)*line + vec3(.018,.19,.28)*exp(-4.*r*r);
}

void fragment() {
	// Keep the reverse of thin, two-sided enamel lit at grazing angles.
	if (dot(NORMAL,VIEW) < 0.) { NORMAL = -NORMAL; }
	vec3 n = abs(normalize(axis));
	vec2 p = n.y>max(n.x,n.z) ? pos.xz : (n.x>n.z ? pos.zy : pos.xy);
	// Use a continuous oblique print across curved shells, with no axis seams.
	if (surface_kind == 6) { p = vec2(pos.x+.55*pos.z,pos.y+.41*pos.z); }
	vec3 rel = (pos-center)/extent;
	vec2 panel = n.y>max(n.x,n.z) ? rel.xz : (n.x>n.z ? rel.zy : rel.xy);
	if (studio_five && (surface_kind==1 || surface_kind==7 || surface_kind==8)) {
		panel = UV;
	}
	float facing = abs(dot(NORMAL,VIEW));
	float edge = pow(1.-min(facing,1.),3.);
	vec2 loom = vec2(p.x+p.y,p.x-p.y)*170.;
	float grain = hash(floor(p*2350.))-.5;
	float aa = 1.-smoothstep(.34,1.12,length(fwidth(loom)));
	float weave = sin(loom.x*3.14159)*sin(loom.y*3.14159)*aa;
	float stripe = abs(panel.y);
	float border = smoothstep(.926,.952,max(abs(panel.x),stripe));
	vec3 ink = vec3(.016,.023,.036);
	vec3 c = ink;
	vec3 glow = vec3(0.);
	float rough = .29;
	float metal = .26;
	float coat = .48;
	if(surface_kind==10) {
		// Brushed anodized metal, with narrow reflections from the studio strips.
		vec3 reflected = reflect(-VIEW,NORMAL);
		float key = pow(max(0.,dot(normalize(reflected.xz),normalize(vec2(-.91,.42)))),36.);
		float rim = pow(max(0.,dot(normalize(reflected.xz),normalize(vec2(.93,-.31)))),72.);
		float brush = hash(vec2(floor(pos.y*3100.),.5));
		c = vec3(.045,.051,.062)*(.77+.32*brush);
		glow = (vec3(.112,.135,.16)*key+mix(vec3(.18),accent*.38,.63)*rim)*(.84+.25*brush);
		rough = .23+.12*brush;
		metal = .84;
		coat = .22;
	} else if(surface_kind == 3) {
		c = vec3(.019,.024,.035)*(.96+.35*weave);
		if (studio_five) {
			float stitch = abs(abs(pos.z-center.z)-.072);
			float hem = smoothstep(.008,.009,stitch)*(1.-smoothstep(.010,.011,stitch));
			c *= .73+.50*weave+hem*.93;
			c += vec3(.012,.013,.015)*hem;
		}
		c += accent*.34*smoothstep(.76,.86,abs(rel.z))*(1.-smoothstep(.89,.96,abs(rel.z)));
		rough = .74;
		metal = .0;
		coat = .0;
	} else if(surface_kind == 4) {
		c = mix(ink,accent,.016);
		rough = .38;
		metal = .56;
		coat = .14;
	} else if(surface_kind == 5) {
		c = accent*.68;
		glow = accent*.14;
		metal = .42;
	} else if(edition == 0) {
		// Fired copper, graphite satin and a double pinstripe on the wrap.
		c = mix(vec3(.43,.089,.015),vec3(.88,.31,.067),.45+grain*.11);
		metal = .61;
		if(surface_kind==1) {
			float d = studio_five ? abs(rel.x+.24*rel.y-.23) : abs(panel.x-.24*panel.y+.09);
			float bands = 1.-smoothstep(.105,.12,d)+.78*(1.-smoothstep(.012,.027,abs(d-.183)));
			c = mix(vec3(.042,.059,.081),c,max(bands,border*.64));
			rough = .43-bands*.21;
		}
	} else if(studio_five && edition==2) {
		c = vec3(.26,.285,.32);
		metal = .74;
		rough = .23;
		if(surface_kind==8) {
			c = vec3(.022,.033,.041);
			float trace = smoothstep(.89,.98,abs(sin(panel.y*16.+floor(panel.x*4.))));
			c += vec3(.38,.24,.09)*trace*.58;
		}
	} else if(edition == 1) {
		vec2 q = p*15. + vec2(3.2,9.9);
		float fog = clouds(q*1.4);
		float filaments = clouds(q*3.+fog*3.);
		float belt = abs(sin(1.8*q.y+q.x+fog*4.2));
		float dust = pow(max(0.,1.-belt*.88),2.)*filaments;
		c = mix(vec3(.004,.009,.043),vec3(.018,.091,.39),fog*fog*1.7);
		c += vec3(.34,.023,.66)*dust;
		glow = vec3(.21,.033,.39)*dust+vec3(.19,.45,.96)*pow(dust,3.);
		glow += vec3(.78,.86,1.)*(1.92*stars(p*60.)+.48*stars(p*153.));
		if(studio_five) {
			float gas = clouds(p*32.+fog*1.9);
			float cloud = exp(-4.3*abs(2.*gas-1.07)) * smoothstep(.24,.69,filaments);
			vec3 nebula = mix(vec3(.45,.056,.39),vec3(.018,.42,.65),smoothstep(.29,.69,fog));
			c = c*.23+nebula*cloud*.42;
			glow = glow*.53+nebula*cloud*.47+vec3(.85,.83,.74)*pow(cloud,4.);
		}
	} else if(edition == 3) {
		vec2 q = p*29.;
		float water = clouds(q*.6);
		float lace = abs(sin(q.y*3.+water*14.)+cos(q.x*3.+water*11.));
		c = mix(vec3(.002,.016,.051),vec3(.003,.22,.29),water*water*1.8);
		glow = vec3(.0,.48,.57)*(.18*exp(-6.*lace)+.62*stars(q*3.));
		if(studio_five) {
			c *= .61;
			glow *= .52;
			glow += vec3(.13,.86,.96)*stars(p*94.);
			if(surface_kind==1 && n.y<.52) {
				vec2 uv = panel*vec2(n.x>n.z ? 1.32 : .90,.87)-vec2(.0,.25);
				glow += medusa(uv)*.82;
			}
			if(surface_kind==7 && n.y<.79) {
				glow += medusa(panel*vec2(1.37,.72)-vec2(.0,.20))*.86;
			}
		} else if(surface_kind==1) {
			vec2 uv = panel*vec2(.91,.80)+vec2(.01,-.22);
			if(n.x>n.z && n.x>n.y) {uv.x *= 1.64;}
			glow += medusa(uv);
			glow += .55*medusa((uv-vec2(.64,.18))*2.6);
		}
	} else {
		float f = clouds(p*26.+vec2(4.2,7.1));
		float channel = abs(sin(p.x*41.+p.y*58.+f*7.2));
		float fork = abs(sin(p.y*82.-p.x*54.+f*9.));
		float arc = exp(-23.*channel)+.52*exp(-32.*fork)*(1.-channel);
		c = vec3(.014,.006,.033)+vec3(.064,.011,.16)*f*f;
		c *= 1.+.25*weave;
		glow = vec3(.30,.012,.87)*exp(-5.4*channel)+vec3(.75,.29,1.92)*arc;
		if (studio_five) {
			float haze = clouds(p*67.+f*3.);
			glow *= .58+haze*.6;
			glow += vec3(.46,.016,.37)*exp(-3.*fork)*haze;
			glow += vec3(1.,.33,.77)*stars(p*105.)*.61;
		}
	}
	if(surface_kind==2 || surface_kind==6) {
		float strength = edition==0 ? .0 : (edition==4 ? .29 : .48);
		c = mix(ink,c,strength)*(.95+.26*weave);
		glow *= edition==4 ? .99 : .44;
		rough = .34+.07*weave;
		metal = .36;
	}
	if(surface_kind==6) {
		float trim = smoothstep(.80,.84,abs(rel.y))*(1.-smoothstep(.86,.91,abs(rel.y)));
		c = mix(c,accent*.55,trim);
		glow = glow*(.29+.29*(1.-smoothstep(.52,.76,abs(rel.y))))+accent*trim*.23;
	}
	if(studio_five) {
		if(surface_kind==2 || (surface_kind==9 && edition!=2)) {
			float amount = surface_kind==2 ? .033 : .19;
			c = mix(vec3(.014,.019,.025),c,amount)*(.92+.47*weave);
			glow *= amount;
			if(edition==2) { c = vec3(.085,.097,.11); }
		}
		if(surface_kind==6 || surface_kind==7 || surface_kind==8 || surface_kind==1) {
			rough = .18;
			coat = .91;
			metal = .19;
			glow += accent*edge*.22;
		}
	}
	if(surface_kind==1) {
		c += border*vec3(.044,.055,.064);
		rough -= border*.08;
	}
	if(studio_five) {
		if(surface_kind==2 || surface_kind==3 || surface_kind==9) {
			rough = surface_kind==3 ? .78 : .51+.06*weave;
			coat = .04;
			metal = surface_kind==3 ? .0 : .15;
			c *= .76;
			SPECULAR = .26;
			if(surface_kind==9 && edition==0) {c = vec3(.026,.032,.039)*(.96+.3*weave);}
		}
		if(surface_kind==1 || surface_kind==8 || surface_kind==7) {
			float shade = smoothstep(.0,.31,1.-abs(panel.x)) * smoothstep(.0,.24,1.-abs(panel.y));
			c *= .47+.34*shade;
			glow *= .53+.28*shade;
			coat = .57;
			rough = .26;
			if(surface_kind==1) {
				float seam = max(abs(panel.x),abs(panel.y));
				float piping = exp(-110.*abs(seam-.856));
				float lip = smoothstep(.84,.93,seam);
				c = mix(c,vec3(.022,.029,.04),lip*.61);
				glow = glow*(1.-lip*.47)+accent*piping*.12;
				rough = .19+.08*lip;
			}
		}
	}
	ALBEDO = c*(1.+grain*.082);
	METALLIC = metal;
	ROUGHNESS = clamp(rough+grain*.055,.12,.81);
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = .19;
	EMISSION = glow+accent*edge*.07;
	if (surface_kind == 4) { EMISSION += vec3(.006,.007,.009); }
	NORMAL = normalize(NORMAL+vec3(.018*grain,.023*weave,0.));
}
