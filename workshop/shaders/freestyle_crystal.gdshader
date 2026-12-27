shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, specular_schlick_ggx;

uniform vec3 center;
uniform vec3 extent;
uniform bool curved = false;
varying vec3 rel;
varying vec3 axis;

void vertex() {
	rel = ((MODEL_MATRIX * vec4(VERTEX,1.)).xyz-center)/extent;
	axis = MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment() {
	vec3 n = abs(normalize(axis));
	vec2 uv = n.y>max(n.x,n.z) ? rel.xz : (n.x>n.z ? rel.zy : rel.xy);
	float fresnel = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.6);
	float d = max(abs(uv.x),abs(uv.y));
	if (curved) {
		// One wrap around the entire rim, independent of its changing normals.
		uv = vec2(rel.x + .54*rel.z, rel.y);
		d = abs(rel.y);
	}
	float bevel = smoothstep(.88,.995,d);
	float seam = exp(-92.*abs(d-.875));
	// Two offset decorative foil inclusions suspended in the clear resin.
	vec2 under = uv+.12*VIEW.xy;
	float foil = abs(sin(6.*under.x+1.4*sin(3.*under.y)+2.*under.y));
	float copper = exp(-15.*foil)*(curved ? .51 : 1.);
	float silver = exp(-31.*abs(foil-.27));
	float glint = smoothstep(.87,1.,sin(8.*uv.x+3.*uv.y))*.15;
	ALBEDO = mix(vec3(.36,.401,.44),vec3(.88,.32,.108),copper);
	SPECULAR = .85;
	ROUGHNESS = .105+.08*silver;
	METALLIC = .13+.48*copper;
	CLEARCOAT = 1.;
	CLEARCOAT_ROUGHNESS = .09;
	EMISSION = vec3(.65,.78,.92)*(.18*bevel+.43*seam+.25*silver+glint+.28*fresnel)
		+ vec3(.92,.21,.024)*copper;
	ALPHA = clamp(.17+.52*fresnel+.25*bevel+.45*seam+.7*copper+.26*silver+glint,.17,.94);
}
