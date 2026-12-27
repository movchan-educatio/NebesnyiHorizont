shader_type spatial;
render_mode cull_back;

uniform vec3 accent : source_color;
uniform float power;
uniform bool ticks;
uniform bool studio_five = false;
uniform bool freestyle = false;
uniform vec4 supports[4];
varying vec3 local;

void vertex() {
	local = VERTEX;
}

float line(float d, float w, float aa) {
	return 1.0-smoothstep(w-aa,w+aa,abs(d));
}

void fragment() {
	vec2 p = local.xz;
	float r = length(p);
	float aa = max(0.0006,fwidth(r)*0.65);
	float a = atan(p.y,p.x+0.00001);
	float groove = line(r-0.886, 0.016,aa);
	float ring = line(r-0.886, power > 0.0 ? 0.0052 : 0.0025, aa);
	float rim = smoothstep(0.89,0.91,r);
	float marks = line(r-0.96,0.0016,aa);
	float seat = length(p*vec2(1.48,0.78));
	float shadow = 0.58*exp(-20.0*seat*seat)+0.36*exp(-6.7*r*r);
	for (int i=0; i<4; i++) {
		vec2 foot = p-supports[i].xy;
		shadow += supports[i].z*exp(-supports[i].w*dot(foot,foot));
		if (freestyle) {
			vec2 arm = supports[i].xy;
			vec2 delta = p - arm*clamp(dot(p,arm)/max(dot(arm,arm),0.001),0.0,1.0);
			shadow += supports[i].z*(0.89*exp(-162.0*dot(foot,foot)) + 0.52*exp(-94.0*dot(delta,delta)));
		}
	}
	float angular = abs(fract(a*1.909859+0.5)-0.5)*0.524;
	float fastener = length(vec2(r-0.939,angular));
	marks += line(fastener,0.007,aa)+0.5*line(fastener-0.009,0.001,aa);
	marks += line(angular,0.0009,aa)*smoothstep(0.6,0.72,r);
	if (ticks) {
		float minor = abs(fract(a*38.197+0.5)-0.5)*0.02618;
		marks += line(minor,0.0011,aa)*line(r-0.918,0.008,aa);
	}
	float grain = fract(52.982*fract(dot(floor(p*640.0),vec2(0.06711,0.005837))));
	float shade = 0.027+0.006*rim+0.003*grain;
	shade *= 1.0-0.68*groove;
	shade *= 1.0-0.69*clamp(marks,0.0,1.0);
	shade *= 1.0-0.85*smoothstep(0.0,0.026,-local.y);
	float contact = 1.0-clamp(shadow,0.0,0.94);
	ALBEDO = vec3(0.93,0.98,1.04)*contact*(shade+0.20*ring);
	METALLIC = 0.19+rim*0.22+ring*0.35;
	ROUGHNESS = 0.75-0.17*rim-0.29*ring;
	SPECULAR = 0.16*contact;
	AO = contact;
	EMISSION = accent*power*(ring+0.075*exp(-38.0*abs(r-0.886)));
	if (freestyle) {
		ALBEDO *= mix(vec3(0.48,0.56,0.71),vec3(1.28,1.41,1.58),smoothstep(-0.75,0.8,p.y-p.x*0.4));
		ALBEDO *= 1.0-0.78*ring;
		EMISSION *= 0.45;
	}
	if (studio_five) {
		float channel = line(r-.471,.0023,aa)+line(r-.856,.0018,aa)+line(r-.72,.0011,aa);
		float bolt = length(vec2(r-.81,angular*.81));
		float head = line(bolt-.007,.002,aa);
		float recess = line(bolt,.009,aa);
		float light_pool = smoothstep(-.71,.78,dot(p,vec2(.48,.88)));
		float lathe = sin(1400.*r)*.019;
		ALBEDO *= (.72+.61*light_pool+lathe+.15*grain)*(1.-.73*channel-.68*recess);
		ALBEDO += vec3(.036)*head + vec3(.021)*line(r-.475,.0008,aa);
		ROUGHNESS = .63-.17*light_pool-.24*head+.035*grain;
		METALLIC = .34+.25*rim+.36*head;
		EMISSION += accent*power*.16*exp(-42.*abs(r-.886));
	}
}
