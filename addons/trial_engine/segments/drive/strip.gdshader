shader_type spatial;
render_mode unshaded;
uniform vec4 trim : source_color;
uniform bool marquee;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 uv = vec2(local.x+local.z,local.y);
	vec3 pink = vec3(1.,.018,.47);
	vec3 gold = vec3(1.,.78,.27);
	vec3 c = vec3(.057,.004,.082);
	if(marquee){
		vec2 edge = abs(UV-.5)*2.;
		vec2 grid = fract(UV*vec2(19.,7.))-.5;
		float dots = 1.-smoothstep(.23,.38,length(grid));
		float frame = max(edge.x,edge.y);
		c += pink*.25 + trim.rgb*smoothstep(.90,.98,frame);
		c += gold*dots*step(.76,max(edge.x,edge.y*.91));
		c += trim.rgb*.65*(1.-smoothstep(.005,.025,abs(max(edge.x,edge.y*.93)-.80)));
	}else{
		vec2 cell = uv*vec2(2.6,1.55);
		vec2 f = abs(fract(cell)-.5);
		float lit = fract(sin(dot(floor(cell),vec2(76.12,32.56)))*4851.);
		float pane = (1.-smoothstep(.21,.34,f.x))*(1.-smoothstep(.13,.24,f.y));
		c += mix(trim.rgb,gold,step(.85,lit))*pane*step(.32,lit)*.84;
		c += pink*(.12+.7*smoothstep(.41,.49,f.y));
		c += trim.rgb*(1.-smoothstep(.012,.04,abs(fract(uv.x*.37)-.5)));
	}
	ALBEDO=c;
}
