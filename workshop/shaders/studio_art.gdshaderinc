#include "res://workshop/shaders/freestyle_medusa.gdshaderinc"

float hash(vec2 p0){
	vec3 q=fract(p0.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float value(vec2 q){
	vec2 i=floor(q);
	vec2 f=fract(q);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}

float mist(vec2 q){
#ifdef WORKSHOP_FLEET
	// Calibrated 5-octave procedural fBM matches the studio exhibit frequency scale
	// with zero texture tiling or high-frequency aliasing on Mobile & Forward+.
	float sum=0.;
	float a=.535;
	for(int i=0;i<5;i++){
		sum+=a*value(q);
		q=mat2(vec2(1.64,1.29),vec2(-1.29,1.64))*q+4.291;
		a*=.505;
	}
	return sum;
#else
	float sum=0.;
	float a=.52;
	for(int i=0;i<7;i++){
		sum+=a*value(q);
		q=mat2(vec2(1.64,1.29),vec2(-1.29,1.64))*q+4.291;
		a*=.505;
	}
	return sum;
#endif
}

float stars(vec2 q){
	vec2 cell=floor(q);
	float seed=hash(cell);
	vec2 d=fract(q)-.14-.72*vec2(hash(cell+2.),hash(cell-5.));
	float s=max(.046,length(fwidth(q))*.39);
	return exp(-dot(d,d)/(s*s))*smoothstep(.49,.98,seed)*min(1.,.135/s);
}

float crisp_stars(vec2 q){
	vec2 cell=floor(q);
	float seed=hash(cell);
	vec2 d=fract(q)-.16-.68*vec2(hash(cell+3.1),hash(cell-4.7));
	float s=max(.038,length(fwidth(q))*.34);
	float bright=smoothstep(.66,.995,seed);
	return exp(-dot(d,d)/(s*s))*bright*bright*min(1.,.125/s);
}

vec3 cloud(vec2 v){
	float swirl=mist(v*3.7+vec2(9.,7.));
	float w=mist(v*11.3+vec2(swirl*3.2,8.));
	float wisps=mist(v*36.4+vec2(w*3.8,swirl*.8));
	float y=v.y-.39*v.x-.54*(swirl-.52);
	float plume=exp(-abs(y+.4*(w-.52))*8.5-2.85*v.x*v.x);
	float knots=pow(clamp(.25*swirl+.82*w+.66*wisps-.26,0.,1.),2.);
	float warm=smoothstep(-.08,.155,y+.49*(w-.52)+.14*sin(7.*v.x+3.));
	vec3 tint=mix(vec3(.138,.043,.295),vec3(.025,.174,.398),warm);
	vec3 base=vec3(.002,.005,.018)+vec3(.009,.024,.063)*swirl*swirl;
	// Fine extinction lanes break up the luminous core and leave deep blue edges.
	float lane=1.-.74*smoothstep(.46,.75,wisps)*smoothstep(.34,.59,w);
	float flare=exp(-28.*dot(v*vec2(.85,1.),v*vec2(.85,1.)));
	base+=tint*knots*(.09+plume*1.76)*lane;
	base+=vec3(.83,.92,.81)*flare*knots*plume*(.38+1.86*wisps)*lane;
	return base+vec3(.06,.019,.084)*plume*w;
}

vec3 storm(vec2 q) {
	float f=mist(q*3.4+vec2(8.3,2.9));
	float branch=mist(q*11.+vec2(f*2.,.45));
	float x=q.y+.26*q.x+f*.59+branch*.19;
	float bolt=abs(sin(x*7.2+.66));
	float fork=abs(sin((x+.45*q.x+branch*.2)*11.5));
	float arc=exp(-28.*bolt)+.6*exp(-37.*fork)*(1.-bolt);
	return vec3(.012,.003,.035)+vec3(.15,.023,.48)*exp(-5.9*bolt)*branch
		+vec3(.68,.39,1.32)*arc*(.43+.54*f)+vec3(.079,.011,.21)*f*f;
}
