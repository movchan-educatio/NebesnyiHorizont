shader_type spatial;
render_mode specular_schlick_ggx;

// Blender +Y aft, +Z up. The shared print is continuous over the bevels.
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
	float w=mist(v*9.3+vec2(swirl*3.2,8.));
	float wisps=mist(v*23.4+vec2(w*3.8,swirl*.8));
	float y=v.y-.46*v.x-.51*(swirl-.52);
	float plume=exp(-abs(y+.36*(w-.52))*7.-1.6*v.x*v.x);
	float knots=pow(clamp(.26*swirl+.85*w+.6*wisps-.23,0.,1.),2.);
	float warm=smoothstep(-.12,.2,y+.42*(w-.5)+.135*sin(7.*v.x+3.));
	vec3 tint=mix(vec3(.32,.071,.33),vec3(.027,.239,.482),warm);
	vec3 base=vec3(.005,.008,.029)+vec3(.022,.044,.11)*swirl*swirl;
	base+=tint*knots*(.39+plume*1.93);
	float flare=exp(-17.*dot(v*vec2(.66,1.),v*vec2(.66,1.)));
	base+=vec3(.85,.77,.64)*flare*knots*plume*(.49+1.14*wisps);
	base+=vec3(.086,.035,.115)*plume*w;
	return base;
}

void fragment(){
	vec3 n=normalize(axis);
	float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float grain=hash(floor((p.xy+p.z*.62)*29.))-.5;
	vec3 refl=reflect(-VIEW,NORMAL);
	vec3 cold=vec3(.26,.79,.94);
	vec3 lilac=vec3(.76,.39,1.);
	vec3 rim=mix(cold,lilac,smoothstep(-.36,.36,refl.x));
	if(kind==4) {
		vec2 q=abs(n.y)>.59 ? p.xy : vec2(p.x+p.y,p.z);
		vec2 u=vec2(q.x+q.y,q.x-q.y)*1.34;
		float twill=sin(u.x*3.14159)*sin(u.y*3.14159);
		twill*=1.-smoothstep(.31,1.,length(fwidth(u)));
		ALBEDO=vec3(.013,.017,.023)*(.98+.39*twill+.17*grain);
		ROUGHNESS=.38+.067*twill+.046*grain;
		METALLIC=.34;
		CLEARCOAT=.21;
		CLEARCOAT_ROUGHNESS=.29;
		NORMAL=normalize(NORMAL+vec3(.024*twill,.014*grain,0.));
		EMISSION=rim*edge*.046;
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
		float dust=stars(dust_p*1.26)+.52*stars(dust_p*2.8);
		vec3 galaxy=cloud(q);
		if(kind==3){
			galaxy=vec3(.011,.016,.046)+galaxy*.25;
			dust*=.52;
		}
		ALBEDO=galaxy*.62;
		EMISSION=galaxy*(kind==3?.31:.63)+vec3(.79,.84,1.)*dust*.93+rim*edge*.145;
		ROUGHNESS=(kind==3?.245:.179)+grain*.04;
		METALLIC=kind==3?.39:.23;
		CLEARCOAT=kind==3?.56:.86;
		CLEARCOAT_ROUGHNESS=.157;
	}
}
