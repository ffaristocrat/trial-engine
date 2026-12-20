shader_type spatial;
render_mode unshaded;
uniform vec4 neon : source_color;
uniform vec4 wall : source_color;
varying vec3 local;
void vertex(){
	local=VERTEX;
}
void fragment(){
	vec2 p=vec2(local.x+local.z,local.y)*vec2(4.,2.5);
	float occupied=fract(sin(dot(floor(p),vec2(34.13,91.72)))*872.3);
	vec2 pane=abs(fract(p)-.5);
	float glass=(1.-smoothstep(.22,.3,pane.x))*(1.-smoothstep(.115,.2,pane.y));
	ALBEDO=wall.rgb+neon.rgb*(.055+.94*glass*step(.45,occupied)+.27*step(.46,max(pane.x,pane.y)));
}
