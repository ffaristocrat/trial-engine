shader_type sky;
uniform vec4 sun : source_color;
uniform vec4 horizon : source_color;
uniform vec4 night : source_color;
uniform float decision;
uniform float sweep;
uniform int stage;
uniform int previous;
uniform float blend;
vec3 scenery(vec2 p,int biome){

	float h=max(0.,p.y);
	vec3 light=mix(horizon.rgb,vec3(.21,.7,1.),decision*.34);
	vec3 dusk=mix(light,night.rgb,smoothstep(0.,.38,h));
	if(biome==3){
		vec3 sky=mix(horizon.rgb,night.rgb,smoothstep(0.,.32,h));
		for(int i=0;i<4;i++){
			float side=i%2==0?1.:-1.;
			float axis=side*(.11+float(i)*.024)-side*h*(.46+.48*sin(sweep+float(i)*1.7));
			float beam=abs(p.x-axis)/(.006+h*.095);
			sky+=vec3(.68,.33,.61)*exp(-beam*beam)*exp(-h*3.);
		}
		return sky;
	}
	float d=length(p-vec2(biome==1?-.21:0.,.103));
	dusk+=sun.rgb*.35*exp(-d*7.);
	float bars=smoothstep(.1,.17,fract(p.y*57.));
	float disc=1.-smoothstep(.096,.098,d);
	vec3 solar=mix(sun.rgb,vec3(1.,.98,.79),smoothstep(.015,.19,h));
	dusk=mix(dusk,solar,disc*(biome==0?max(bars,smoothstep(.07,.12,h)):1.));
	if(biome==0){
		vec2 cell=floor(p*260.);
		float star=fract(sin(dot(cell,vec2(12.93,78.23)))*4303.);
		dusk+=step(.994,star)*smoothstep(.15,.3,h)*(.7-length(fract(p*260.)-.5));
	}else{
		float hills=.025+.018*sin(p.x*19.)+.012*cos(p.x*43.)+.006*sin(p.x*105.);
		if(biome==1 && p.y<hills) dusk=mix(vec3(.64,.14,.11),light,.32);
		if(biome==2) dusk+=vec3(.3,.115,.06)*smoothstep(.66,.9,sin(h*44.+sin(p.x*10.)))*exp(-h*7.);
	}
	return dusk;
}
void sky(){
	COLOR=mix(scenery(EYEDIR.xy,previous),scenery(EYEDIR.xy,stage),blend);
}
