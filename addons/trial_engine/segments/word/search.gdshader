shader_type canvas_item;
render_mode unshaded;

uniform float half_width;
uniform float radius;
uniform float aspect;
uniform float sweep;
uniform vec4 light_color : source_color;

void fragment(){
	vec2 p = UV * vec2(1280.,720.);
	float d = distance(p,vec2(640.,360.));
	float beam = radius > 0. ? 1.-smoothstep(max(0.,radius-16.),radius,d) : 0.;
	float scan = 1.-smoothstep(.24*half_width,half_width,abs(p.x-sweep));
	float lit = max(beam,scan);
	vec2 uv = (UV-.5)*vec2(1./min(aspect,1.),min(aspect,1.))+.5;
	if (aspect < 1.) { uv.y = UV.y * max(aspect,.48); }
	vec4 tex = texture(TEXTURE,clamp(uv,vec2(0.),vec2(1.)));
	tex.a *= step(0.,uv.x)*step(uv.x,1.);
	float tone = dot(tex.rgb,vec3(.24,.63,.13))*tex.a;
	float grid = max(step(.967,fract(p.x/32.)),step(.967,fract(p.y/32.)));
	float halo = max(0.,1.-length((p-vec2(640.,330.))/vec2(850.,550.)));
	vec3 blue = light_color.rgb;
	vec3 col = vec3(.012,.032,.082) + blue * (.035 + .105*halo + grid*.05);
	col += blue * (lit*(.11+1.22*tone+.085*grid));
	col += vec3(.34,.61,.72)*smoothstep(0.,18.,radius)*exp(-abs(d-radius)*.42);
	col *= .53 + .47*smoothstep(0.,120.,min(p.y,720.-p.y));
	COLOR = vec4(col,1.);
}
