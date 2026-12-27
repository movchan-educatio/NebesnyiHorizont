// Umbrella, luminous radial ribs, scalloped skirt and trailing filaments.
vec3 medusa(vec2 p) {
	p.x += p.y*.21;
	float t = max(0.,-p.y);
	float skirt = p.y + .032*cos(21.*p.x);
	float r = length(p*vec2(1.,1.26));
	float cap = (1.-smoothstep(.405,.428,r))*smoothstep(-.045,.0,skirt);
	float rib = pow(.5+.5*cos(13.*atan(p.y+.11,p.x)),6.);
	float edge = abs(r-.404);
	float line = exp(-62.*edge)*smoothstep(-.04,.02,skirt);
	line += exp(-68.*abs(skirt))*(1.-smoothstep(.35,.43,abs(p.x)));
	float tendril = 0.;
	for(int k=-3;k<=3;k++) {
		float f = float(k);
		float dx = p.x-.093*f-.045*sin(13.*t+f*1.7)-.08*t*sin(f+5.*t);
		float fade = smoothstep(-.05,.06,-p.y)*(1.-smoothstep(.3,.91-.08*abs(f),t));
		tendril += fade*exp(-94.*abs(dx));
	}
	return vec3(.18,.98,1.)*(cap*(.24+.32*rib)+.60*tendril)
		+ vec3(.66,.86,1.)*line + vec3(.018,.19,.28)*exp(-4.*r*r);
}
