shader_type spatial;
render_mode specular_schlick_ggx;

// Blender +Y aft, +Z up. The shared print is continuous over the bevels.
// Use the calibrated 5-octave procedural fBM (matches fleet & exhibit scale while cutting ~30% ALU on iGPU/Mobile).
#define WORKSHOP_FLEET
#include "res://workshop/shaders/studio_art.gdshaderinc"

uniform int edition = 1;
uniform int kind; // pack, inlays, domes, blades, carbon, optics
varying vec3 p;
varying vec3 axis;

void vertex(){
	vec3 w = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	p = vec3(w.x,-w.z,w.y)*250.;
	axis = MODEL_NORMAL_MATRIX*NORMAL;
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
				ink=vec3(.016,.006,.03)+vec3(.22,.085,.48)*smoothstep(35.,52.,radius)*(.21+edge*.7);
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
			EMISSION+=vec3(.06,.07,.085)*box;
			ALBEDO=mix(vec3(.015,.022,.028),ALBEDO,.61);
		}
		ROUGHNESS=(blade?.435:.28)+grain*.064;
		METALLIC=blade?.09:(edition==0?.48:.25);
		CLEARCOAT=blade?.075:.45;
		CLEARCOAT_ROUGHNESS=.205;
	}
}
