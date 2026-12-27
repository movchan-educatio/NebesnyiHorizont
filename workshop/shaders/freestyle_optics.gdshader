shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform int kind;
uniform bool marine;
void vertex(){
	// Give the clear inlays room for the component packages underneath.
	vec3 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(kind==1 && length(pos.xz)>.17){
		float lift=smoothstep(-15.42,-14.63,pos.y*250.);
		VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(.0,.0075*lift,.0);
	}
}
void fragment() {
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.15);
	vec3 r=reflect(-VIEW,NORMAL);
	float strip=exp(-28.*abs(r.y-.52))*smoothstep(.14,.42,abs(r.x));
	vec3 tint=marine ? vec3(.018,.275,.33) : vec3(.22,.24,.26);
	ALBEDO=tint;
	ROUGHNESS=kind==3 ? .20 : .124;
	SPECULAR=.73;
	METALLIC=.13;
	CLEARCOAT=.78;
	CLEARCOAT_ROUGHNESS=.126;
	ALPHA=min(1.,(.13+.54*rim+.16*strip)+(kind==3?.16:.0)+(marine?.24:.0));
	EMISSION=(tint+vec3(.04,.06,.07))*(.62*rim+.67*strip+(marine?.24:.0));
}
