shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float velocity;
uniform float glow;

void fragment(){
	vec2 uv = SCREEN_UV;
	vec2 ray = uv-vec2(.5,.41);
	float edge = smoothstep(.175,.52,length(ray*vec2(1.12,.64)));
	vec2 step_uv = ray*edge*velocity*.012;
	vec3 base = textureLod(frame,uv,0.).rgb;
	if(edge*velocity>.001){
		for(int i=1;i<=4;i++){
			base += textureLod(frame,uv+float(i)*step_uv,0.).rgb;
			base += textureLod(frame,uv-float(i)*step_uv,0.).rgb;
		}
		base /= 9.;
	}
	vec3 bloom = vec3(0.);
	for(int i=2;i<=5;i++){
		vec3 halo = textureLod(frame,uv,float(i)).rgb;
		float peak = max(halo.r,max(halo.g,halo.b));
		bloom += halo*smoothstep(.26,.86,peak)*.36;
	}
	COLOR = vec4(base+(1.-base)*bloom*glow,1.);
}
