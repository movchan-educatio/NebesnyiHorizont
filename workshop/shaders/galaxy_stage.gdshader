shader_type spatial;
render_mode cull_back;
varying vec2 xy;

void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	xy=vec2(p.x,-p.z)*250.;
}

float line(float d,float w,float aa){
	return 1.-smoothstep(w-aa,w+aa,abs(d));
}

void fragment(){
	vec2 p=xy;
	float r=length(p);
	float a=atan(p.y,p.x+.0001);
	float aa=max(fwidth(r)*.58,.06);
	float grain=fract(52.982*fract(dot(floor(p*5.),vec2(.06711,.005837))));
	float sector=abs(fract(a*1.909859+.5)-.5)*.5236;
	float seam=line(sector*r,.18,aa)*smoothstep(86.,90.,r);
	float bolt=length(vec2(sector*r-4.,r-127.));
	float small=length(vec2(sector*r-5.,r-152.));
	float s=min(bolt,small);
	float joint=line(r-79.,.47,aa)+line(r-133.,.32,aa)+line(r-145.,.38,aa)
		+line(r-158.,.24,aa)+line(r-138.,.34,aa);
	float shadow=.84*exp(-dot(p*vec2(.032,.015),p*vec2(.032,.015)));
	vec2 feet=abs(p)-vec2(78.,67.);
	shadow+=.81*exp(-dot(feet,feet)*.0036);
	float arm=abs(dot(abs(p),vec2(.6516,-.7586)));
	shadow+=.29*exp(-arm*arm*.006)*(1.-smoothstep(94.,105.,r));
	float mask=1.-min(.92,shadow);
	float ring=line(r-141.4,1.11,aa);
	float groove=line(r-141.4,2.31,aa);
	float machining=.82+.16*grain+.03*sin(r*13.);
	float face=machining*(.91+.11*cos(a*3.))*(1.-.72*clamp(joint+seam+groove,0.,1.));
	face*=1.-.58*line(s,1.64,aa);
	face+=.25*line(s-1.95,.12,aa)+.23*line(r-79.73,.13,aa);
	face*=1.-smoothstep(162.,164.,r)*.52;
	ALBEDO=vec3(.036,.042,.049)*mask*face;
	ROUGHNESS=.63+.054*grain-.11*line(s,1.98,aa);
	METALLIC=.41;
	SPECULAR=.26*mask;
	AO=mask;
	EMISSION=vec3(.31,.405,.97)*(.89*ring+.26*exp(-.49*abs(r-141.4)));
}
