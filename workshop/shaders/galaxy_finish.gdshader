shader_type spatial;
render_mode specular_schlick_ggx;

// Blender +Y aft, +Z up. The shared print is continuous over the bevels.
#include "res://workshop/shaders/freestyle_medusa.gdshaderinc"

uniform int edition = 1;
uniform int kind; // pack, inlays, domes, blades, carbon, optics
varying vec3 p;
varying vec3 axis;

void vertex(){
	vec3 w = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	p = vec3(w.x,-w.z,w.y)*250.;
	axis = MODEL_NORMAL_MATRIX*NORMAL;
}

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
	float sum=0.;
	float a=.52;
	for(int i=0;i<7;i++){
		sum+=a*value(q);
		q=mat2(vec2(1.64,1.29),vec2(-1.29,1.64))*q+4.291;
		a*=.505;
	}
	return sum;
}

float stars(vec2 q){
	vec2 cell=floor(q);
	float seed=hash(cell);
	vec2 d=fract(q)-.14-.72*vec2(hash(cell+2.),hash(cell-5.));
	float s=max(.046,length(fwidth(q))*.39);
	return exp(-dot(d,d)/(s*s))*smoothstep(.49,.98,seed)*min(1.,.135/s);
}

vec3 cloud(vec2 v){
	float swirl=mist(v*3.7+vec2(9.,7.));
	float w=mist(v*11.3+vec2(swirl*3.2,8.));
	float wisps=mist(v*36.4+vec2(w*3.8,swirl*.8));
	float y=v.y-.39*v.x-.54*(swirl-.52);
	float plume=exp(-abs(y+.4*(w-.52))*8.5-2.85*v.x*v.x);
	float knots=pow(clamp(.25*swirl+.82*w+.66*wisps-.26,0.,1.),2.);
	float warm=smoothstep(-.08,.155,y+.49*(w-.52)+.14*sin(7.*v.x+3.));
	vec3 tint=mix(vec3(.194,.038,.278),vec3(.013,.268,.391),warm);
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
	return vec3(.012,.002,.029)+vec3(.29,.012,.57)*exp(-4.6*bolt)*branch
		+vec3(.94,.24,1.54)*arc*(.43+.54*f)+vec3(.11,.006,.23)*f*f;
}

void fragment(){
	vec3 n=normalize(axis);
	float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float grain=hash(floor((p.xy+p.z*.62)*14.))-.5;
	SPECULAR=.47;
	vec3 refl=reflect(-VIEW,NORMAL);
	vec3 cold=vec3(.26,.79,.94);
	vec3 lilac=vec3(.76,.39,1.);
	vec3 rim=mix(cold,lilac,smoothstep(-.36,.36,refl.x));
	if(kind==4) {
		vec2 q=abs(n.y)>.59 ? p.xy : vec2(p.x+p.y,p.z);
		// A staggered 2/2 twill. Adjacent bundles have opposing fibre directions.
		vec2 u=mat2(vec2(.849,.529),vec2(-.529,.849))*q*1.48;
		vec2 local=fract(u)-.5;
		float warp=step(2.,mod(floor(u.x)-floor(u.y),4.));
		float transverse=mix(local.x,local.y,warp);
		float crown=cos(transverse*3.14159);
		float fibre=sin(38.*transverse)*.07;
		float aa=1.-smoothstep(.56,1.41,length(fwidth(u)));
		float glint=mix(.62,1.27,warp);
		float weave=mix(.77,(.32+.78*crown+fibre)*glint,aa);
		float laminate=sin(p.z*18.6)*(1.-smoothstep(.24,.71,abs(n.y)));
		ALBEDO=vec3(.018,.023,.028)*weave*(1.+.14*grain+.18*laminate);
		ROUGHNESS=.435-.084*weave+.045*grain;
		METALLIC=.14;
		SPECULAR=.24;
		CLEARCOAT=.095;
		CLEARCOAT_ROUGHNESS=.32;
		vec2 slope=mix(vec2(.74,-.54),vec2(.54,.74),warp);
		NORMAL=normalize(NORMAL+vec3(slope*.078*aa*sin(transverse*3.14159),0.));
		EMISSION=rim*edge*.035;
	} else if(kind==5) {
		float r=length(vec2(p.x,p.z+17.4))/3.92;
		float iris=smoothstep(.26,.43,r)*(1.-smoothstep(.64,.98,r));
		ALBEDO=vec3(.001,.003,.006)+vec3(.005,.023,.018)*iris;
		ROUGHNESS=.105;
		SPECULAR=.28;
		METALLIC=.23;
		EMISSION=vec3(.013,.051,.063)*iris*(.6+.39*cos(r*43.));
	} else {
		vec2 q;
		if(kind==0){
			q=vec2((p.y+2.)/35.,(p.z-7.4)/30.);
			if(abs(p.y+2.)>21.25) q=vec2(p.x/22.,(p.z-7.4)/26.)*vec2(-1.,1.);
			if(p.z>20.6) q=vec2(p.x/22.,(p.y+2.)/36.);
		} else if(kind==1){
			vec2 pad=abs(p.xy)-vec2(39.06,33.55);
			if(dot(abs(p.xy),vec2(.7586,.6516))>62.) pad=abs(p.xy)-vec2(55.6,47.76);
			q=vec2(pad.x+pad.y,pad.x-pad.y)/24.;
			if(abs(p.x)<12.) q=vec2(p.x,(abs(p.y)-40.1))/18.;
			if(abs(p.x)<10. && p.z> -7.4) q=vec2(-p.x*.053,(p.z-7.4)/23.);
		} else if(kind==2){
			q=vec2(dot(p.xy-vec2(p.x>22.?47.5:1.,62.),vec2(.72,.69)),p.z-45.5)/14.;
		} else {
			q=p.xy/31.;
		}
		vec2 dust_p=vec2(.8*p.x+.62*p.y,p.z+.4*p.y-.45*p.x);
		float dust=stars(dust_p*1.04)+.34*stars(dust_p*2.77);
		bool blade=kind==3;
		bool pack=kind==0 || (kind==1 && abs(p.x)<10. && p.z> -7.4);
		float side=step(21.25,abs(p.y+2.));
		float border=pack ? max(abs(p.z-7.4)/15.,mix(abs(p.y+2.)/23.,abs(p.x)/11.,side)) : .0;
		float shade=1.-.42*smoothstep(.62,1.,border);
		vec3 ink=vec3(.0);
		if(edition==1) {
			// A separate region of the dust field for each inset, without repeating the core.
			if(kind==1 && !pack) q+=vec2(.28*sin(p.x*.08),.12*cos(p.y*.12));
			if(pack && abs(p.y+2.)>21.25) q+=vec2(-.16,.065);
			if(kind==2) q+=vec2(.07*sign(p.x-22.),.04);
			ink=cloud(q);
			if(blade) {
				ink=vec3(.006,.011,.032)+ink*.18;
				dust*=.36;
			}
			ink+=vec3(.7,.85,1.)*dust*.61;
		} else if(edition==4) {
			ink=storm(q)+vec3(.35,.12,.55)*dust;
			if(blade) {
				float radius=length(abs(p.xy)-vec2(78.,67.));
				ink=vec3(.016,.006,.03)+vec3(.95,.065,.31)*smoothstep(35.,52.,radius)*(.21+edge*2.4);
			}
		} else if(edition==3) {
			vec2 v=vec2(.81*p.x+.64*p.y,p.z)*.155;
			float caustic=abs(sin(v.y+mist(v)*6.3)+cos(v.x+mist(v*.54)*7.4));
			ink=vec3(.002,.033,.05)+vec3(.002,.14,.18)*mist(v)*mist(v)+vec3(.0,.28,.34)*exp(-14.*caustic);
			ink+=vec3(.03,.37,.51)*dust;
			if(pack && abs(n.y)<.43) {
				vec2 uv=q*vec2(side>.5?1.65:2.4,1.42)-vec2(.0,.19);
				ink+=medusa(uv)*.82;
			}
			if(kind==6) {
				float along=dot(abs(p.xy),vec2(.7586,.6516))-62.4;
				ink+=medusa(vec2(along*.062,(p.z+17.9)*.082-.18))*.78;
			}
			if(blade) ink=vec3(.004,.099,.115)+vec3(.013,.23,.26)*smoothstep(25.,53.,length(abs(p.xy)-vec2(78.,67.)));
		} else {
			float stripe=pack ? abs(p.x+.22*p.z-3.) : .0;
			float paint=1.-smoothstep(1.3,1.51,stripe)+.81*(1.-smoothstep(.18,.27,abs(stripe-2.51)));
			if(blade) paint=smoothstep(43.,43.4,length(abs(p.xy)-vec2(78.,67.)));
			if(kind==2) paint=.0;
			ink=mix(vec3(.018,.024,.034),vec3(.54,.141,.019),paint);
		}
		ink*=shade;
		ALBEDO=ink*(edition==0 ? 1. : .53);
		EMISSION=ink*(edition==0 ? .0 : (blade?.21:.52))+rim*edge*(blade?.054:.085);
		if(blade) {
			float box=exp(-29.*abs(refl.y-.52))*smoothstep(.27,.76,abs(refl.x));
			EMISSION+=vec3(.19,.21,.23)*box;
		}
		ROUGHNESS=(blade?.265:.215)+grain*.064;
		METALLIC=edition==0?.61:(blade?.34:.25);
		CLEARCOAT=blade?.29:.57;
		CLEARCOAT_ROUGHNESS=.205;
	}
}
