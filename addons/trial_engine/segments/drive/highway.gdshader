shader_type spatial;
render_mode unshaded;
uniform float distance_m;
uniform vec2 phase;
uniform vec2 waves;
uniform vec2 amplitude;
uniform vec4 terrain : source_color;
uniform vec4 rail : source_color;
uniform vec4 lamp : source_color;
uniform float car_x;
uniform float exit_x;
uniform float exit_width;
uniform float impact;
uniform float pace;

varying vec2 local;
void vertex(){
	local=(MODEL_MATRIX * vec4(VERTEX,1.)).xz;
	VERTEX.y += dot(amplitude,sin(phase - waves*local.y));
}
void fragment(){
	float x = local.x;
	float z = local.y;
	float road = z-distance_m;
	float grit = fract(sin(dot(floor(vec2(x*100.,road*28.)), vec2(12.9898,78.233)))*4375.5453);
	float a = abs(x);
	vec3 c = vec3(.014,.021,.069) + vec3(.017,.016,.032)*grit;
	c += rail.rgb * (.03+.1*grit) * exp(-abs(a-4.12)*2.);
	c += lamp.rgb * .12 * pow(abs(cos(road*.2618)),6.) * smoothstep(1.,4.6,a);
	float divider = exit_width>0. ? abs(mod(x+4.2+exit_width,exit_width*2.)-exit_width) : abs(a-1.2);
	c += rail.rgb * (1.-smoothstep(.036,.062,divider))*step(3.,mod(road,5.));
	c += rail.rgb * (1.-smoothstep(.04,.065,abs(a-3.8)));
	c += mix(rail.rgb,vec3(.08),step(.5,fract(road*.5)))*smoothstep(4.,4.03,a);
	if(exit_width>0.){
		float dist = abs(x-exit_x);
		c += rail.rgb*(.28+.14*cos(road*2.-dist*5.))*(1.-smoothstep(exit_width-.12,exit_width,dist));
	}
	float dx = abs(x-car_x);
	c *= .22+.78*smoothstep(.78,1.23,length(vec2(dx,z*.58)));
	c += vec3(1.,.015,.065)*exp(-abs(dx-.54)*6.-abs(z-1.6)*1.3)*(.37+grit*.42+impact);
	c += rail.rgb*.24*exp(-abs(dx-.57)*12.-abs(z-2.)*2.);
	// Short pool of light at cruising speed, longer streaks during acceleration.
	float trail = max(0.,z-1.6);
	float hot = smoothstep(.72,1.14,pace);
	c += rail.rgb * hot * exp(-abs(dx-.57)*24.-trail*(2.4-1.6*hot))*step(1.6,z);
	float dash = smoothstep(.47,.49,fract(road/3.))*(1.-smoothstep(.52,.86,fract(road/3.)));
	c += rail.rgb*.48*dash*exp(-abs(a-3.57)*26.)*pace;
	c += rail.rgb * (1.-smoothstep(.04,.09,abs(a-4.47)));
	ALBEDO=mix(c,terrain.rgb,smoothstep(4.58,4.62,a));
}
