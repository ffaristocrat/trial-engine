shader_type spatial;
render_mode unshaded;
uniform vec4 tint : source_color;
varying vec3 p;
void vertex(){
	p=VERTEX;
}
void fragment(){
	vec3 a=abs(p)/.42;
	float side=min(max(a.x,a.y),min(max(a.y,a.z),max(a.x,a.z)));
	float facet=.4+.6*abs(dot(NORMAL,normalize(vec3(.3,.8,.5))));
	float inner=abs(a.x+a.y+a.z-1.54);
	vec3 glass=mix(vec3(.025,.06,.25),tint.rgb,.46*facet);
	ALBEDO=mix(glass,tint.rgb,smoothstep(.54,.96,side));
	ALBEDO+=vec3(.8,.95,1.)*(smoothstep(.89,.96,side)+.85*(1.-smoothstep(.025,.085,inner)));
}
