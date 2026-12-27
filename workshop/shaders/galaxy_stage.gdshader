shader_type spatial;
render_mode cull_back;
varying vec2 xy;
uniform vec3 ring_tint : source_color;
uniform bool backdrop = false;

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
	float mask=1.-min(.87,shadow*.89);
	float ring=line(r-141.4,1.11,aa);
	float groove=line(r-141.4,2.31,aa);
	float machining=.78+.22*grain+.033*sin(r*13.);
	float face=machining*(.91+.11*cos(a*3.))*(1.-.72*clamp(joint+seam+groove,0.,1.));
	face*=1.-.58*line(s,1.64,aa);
	face+=.25*line(s-1.95,.12,aa)+.23*line(r-79.73,.13,aa);
	face*=1.-smoothstep(162.,164.,r)*.52;
	float pool=.79+.34*smoothstep(-134.,124.,dot(p,vec2(-.69,.72)));
	ALBEDO=vec3(.034,.038,.043)*mask*face*pool;
	ROUGHNESS=.68+.089*grain-.12*line(s,1.98,aa);
	METALLIC=.28;
	SPECULAR=.175*mask*pool;
	NORMAL=normalize(NORMAL+vec3(.021*(grain-.5),.013*sin(r*17.),0.));
	AO=mask;
	EMISSION=ring_tint*(.87*ring+.27*exp(-.42*abs(r-141.4)));
	EMISSION+=vec3(.009,.011,.013)*face*(.32+.68*mask)*(.75+.27*grain);
	if(backdrop) {
		float halo=exp(-dot(p+vec2(85.,-150.),p+vec2(85.,-150.))*.000037);
		ALBEDO=vec3(.0);
		SPECULAR=.0;
		METALLIC=.0;
		EMISSION=vec3(.013,.015,.019)+vec3(.011,.017,.019)*halo;
	}
}
