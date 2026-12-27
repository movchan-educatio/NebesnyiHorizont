shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 pigment : source_color;
uniform float satin;
uniform float metallic;
uniform vec3 cool : source_color;
uniform vec3 warm : source_color;
varying vec3 pos;
varying vec3 axis;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz*250.;
	axis=MODEL_NORMAL_MATRIX*NORMAL;
}
float grain(vec2 p){
	return fract(52.982*fract(dot(floor(p),vec2(.06711,.005837))));
}
void fragment(){
	vec3 n=normalize(axis);
	vec3 r=reflect(-VIEW,NORMAL);
	float side=1.-smoothstep(.45,.94,abs(n.y));
	float streak=grain(vec2(pos.y*15.,floor((pos.x-pos.z)*.28)))-.5;
	float polish=grain((pos.xz+pos.y*.38)*19.)-.5;
	float brush=mix(polish,streak,.7*side);
	float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	// Grazing rectangular strip reflections on turned bells and shaft collars.
	vec2 az=normalize(r.xz+vec2(.00001));
	float strip=pow(max(0.,dot(az,normalize(vec2(-.94,.37)))),29.);
	float edge=pow(max(0.,dot(az,normalize(vec2(.91,-.42)))),56.);
	vec3 highlights=mix(cool,vec3(.62,.77,.86),.45)*strip*.23+warm*edge*.21;
	ALBEDO=pigment*(.92+.13*brush);
	METALLIC=metallic;
	ROUGHNESS=clamp(satin+brush*.112+polish*.038,.16,.58);
	NORMAL=normalize(NORMAL+vec3(.006*polish,.021*brush,0.));
	EMISSION=(side*highlights+mix(cool,warm,smoothstep(-.51,.41,r.x))*.084*fresnel)
		*(.68+.18*brush)*metallic;
}
