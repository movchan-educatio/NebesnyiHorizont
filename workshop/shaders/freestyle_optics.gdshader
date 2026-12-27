shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform int edition;
uniform int part;
uniform vec3 accent : source_color;

float speck(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

void fragment() {
	float fresnel = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.4);
	float rim = fresnel;
	vec3 base = vec3(.29,.34,.38);
	vec3 glow = vec3(.0);
	float opacity = .17;
	if (part==0) {
		float tip = smoothstep(.61,1.,UV.x);
		rim = max(fresnel,smoothstep(.84,1.,abs(UV.y))*.69);
		base = mix(vec3(.058,.077,.105),accent,.14);
		opacity = .69;
		if (edition==0) {
			base = mix(vec3(.019,.023,.029),accent*.63,smoothstep(.81,.84,UV.x));
			opacity = .94;
		} else if (edition==1) {
			vec2 p = UV*vec2(145.,22.);
			float dust = smoothstep(.97,1.,speck(floor(p)));
			base = mix(vec3(.013,.029,.089),vec3(.14,.068,.235),tip);
			glow = vec3(.48,.67,1.)*(.37*dust+.11*rim);
		} else if (edition==2) {
			base = vec3(.14,.15,.16);
			opacity = .21;
		} else if (edition==3) {
			base = mix(vec3(.02,.23,.26),vec3(.16,.68,.73),tip);
			base *= .43;
			glow = vec3(.04,.91,1.)*(rim*.25+.22*tip*tip);
			opacity = .59;
		} else {
			base = mix(vec3(.055,.026,.089),vec3(.44,.08,.24),tip*tip);
			glow = vec3(1.,.08,.43)*tip*tip*(.27+1.6*rim);
		}
		float bevel = smoothstep(.91,.99,abs(UV.y));
		glow += mix(vec3(.67,.75,.8),accent,.35)*bevel*.28;
	} else if (edition==3) {
		base = vec3(.02,.44,.45);
		glow = accent*(.12+.25*rim);
		opacity = .48;
	} else {
		float bevel = smoothstep(.76,.99,max(abs(UV.x),abs(UV.y)));
		glow = vec3(.08,.093,.105)*bevel;
		opacity = (part==4 ? .37 : .09)+.16*bevel;
		base *= .65;
		if (part==4) { glow += vec3(.058); }
	}
	vec3 reflection = reflect(-VIEW,NORMAL);
	float strip = smoothstep(.90,.99,dot(reflection,normalize(vec3(-.62,.56,.46))));
	float streak = exp(-29.*abs(reflection.y-.56))*smoothstep(.08,.44,abs(reflection.x));
	glow += vec3(.81,.9,1.)*(.34*strip+.49*streak);
	ALBEDO = base;
	ROUGHNESS = part==0 ? .225 : .115;
	SPECULAR = .82;
	METALLIC = .19;
	CLEARCOAT = .85;
	CLEARCOAT_ROUGHNESS = .14;
	ALPHA = min(1.,opacity+rim*.47);
	EMISSION = glow+mix(vec3(.52,.61,.67),accent,.31)*rim*.32;
}
