shader_type sky;

float panel(vec3 ray,vec3 normal,vec2 size,float turn) {
	vec3 n=normalize(normal);
	vec3 a=normalize(cross(n,vec3(0,1,0)));
	vec3 b=cross(a,n);
	vec2 q=vec2(dot(ray,a),dot(ray,b));
	q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*q;
	q=abs(q)/(size*max(.001,dot(n,ray)));
	return 1.-smoothstep(.61,1.,max(q.x,q.y));
}

void sky(){
	vec3 d=EYEDIR;
	vec3 c=vec3(.022,.026,.037)+vec3(.063,.075,.107)*max(0.,d.y);
	c+=vec3(3.1,3.4,3.6)*panel(d,vec3(-.67,.74,-.48),vec2(.54,.148),-.15);
	c+=vec3(2.1,2.45,2.81)*panel(d,vec3(.05,1.,-.14),vec2(.9,.105),.67);
	c+=vec3(.21,1.47,1.9)*panel(d,vec3(-1.,.14,-.5),vec2(.225,1.12),.02);
	c+=vec3(1.29,.52,1.64)*panel(d,vec3(.64,.1,-1.),vec2(.158,1.1),-.05);
	c+=vec3(1.,1.19,1.25)*panel(d,vec3(.82,.37,.98),vec2(.58,.22),.22);
	c+=vec3(.13,.17,.21)*panel(d,vec3(-.2,-.78,.74),vec2(.94,.47),.08);
	COLOR=c;
}
