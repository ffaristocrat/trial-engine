shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D face : source_color, filter_linear_mipmap, repeat_disable;
uniform float aspect = 1.0;
uniform int lane;
uniform bool live;
uniform bool shouting;
uniform bool silenced;
uniform float attention;
uniform bool selected;
uniform bool focus;
uniform float age;
uniform float impact;
uniform vec2 joint;
uniform vec3 edges;
uniform vec2 pressure;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 point = SCREEN_UV;
	float u = min(point.x / joint.x, 1.0);
	float top = mix(edges.x, joint.y, u);
	float bottom = mix(edges.y, joint.y, u);
	float divide = mix(joint.y, edges.z, max(0.0, (point.x-joint.x)/(1.0-joint.x)));
	int region = point.y >= top && point.y < bottom ? 1 : point.y < divide ? 2 : 3;
	if (region != lane) { discard; }
	float seam = point.x < joint.x ? min(abs(point.y-top),abs(point.y-bottom)) : abs(point.y-divide);
	float push = pressure.x + pressure.y;
	float tilt = pressure.x - pressure.y;
	float lead = lane == 1 ? 0.0 : (lane == 2 ? pressure.x : pressure.y);
	vec2 center = lane == 1 ? vec2(0.099-0.024*push,0.27+0.11*push+0.18*tilt)
		: lane == 2 ? vec2(0.85-0.11*lead,0.17+0.12*tilt)
		: vec2(0.81-0.07*lead,0.625+0.095*tilt);
	float scale = lane == 1 ? 0.44 - 0.10*push : 0.405 - 0.075*push + 0.55*lead;
	// Stagger the entrances, then lean into the line and recover on impact.
	float lean = attention * (1.0 - push);
	center.x += (lane == 1 ? -0.012 : -0.016) * lean;
	center.y += (lane == 2 ? -0.01 : 0.008) * lean;
	scale *= 1.0 + 0.105 * lean;
	float phase = age * 3.4 + float(lane) * 2.1;
	float accent = pow(max(sin(phase),0.0),4.0);
	float entry = clamp(1.0 - (age - float(lane-1)*0.042)*4.7,0.0,1.0);
	float side = lane == 1 ? -1.0 : 1.0;
	center.x += side * (entry*entry*0.32 + impact*0.046 - accent*(0.006+lead*0.014));
	center.y += 0.006*sin(phase) + impact*0.015;
	scale *= 1.0 + accent*(0.025+0.042*lead) - impact*0.13;
	vec2 p = (point - center) * vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.0);
	vec3 tint = lane == 1 ? vec3(0.03,0.38,0.55) : lane == 2 ? vec3(0.43,0.13,0.36) : vec3(0.06,0.20,0.54);
	if (shouting) { tint = vec3(1.0,0.21,0.025); }
	if (focus && selected) { tint = vec3(0.015,0.56,0.77); }
	// Keep the glass on a separate plane during the camera push.
	vec2 glass_p = p + vec2(0.045*lean + 0.035*lead,0.0);
	float r = length(glass_p);
	float ray = sin(atan(glass_p.y,glass_p.x)*28.0 + float(lane)*3.0);
	float dotmask = smoothstep(0.26,0.33,length(fract(FRAGCOORD.xy / 5.0)-0.5));
	vec3 ink = vec3(0.009,0.004,0.013);
	vec3 color = ink + tint * (0.24 + 0.15 * step(0.0,ray) + 0.09*dotmask) * exp(-r*2.2);
	// Brass ribs around fluted glass, tilted with the witness panel.
	float rail = abs(fract((glass_p.x + glass_p.y*0.10)*3.7)-0.5);
	color += tint * (0.14 + 0.14 * rail) * (1.0 - smoothstep(0.23,0.65,r));
	if (rail > 0.44) { color *= 0.25; }
	if (rail > 0.48 || abs(r-0.292)<0.003 || abs(r-0.30)<0.001) { color += mix(tint,vec3(0.97,0.57,0.18),0.38)*0.60; }
	float roll = side * (0.025*sin(phase) + lead*0.09 - impact*0.13 - entry*0.17);
	vec2 local = mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll))) * p;
	vec2 uv = local / (scale * vec2(min(1.0, aspect), min(1.0,1.0/aspect))) + vec2(0.5,0.325);
	// A full figure is shown from the waist up, at the size of the busts beside it.
	if (aspect < 0.70) { uv = local / (scale * vec2(2.8*aspect,2.8)) + vec2(0.5,0.2); }
	if (all(greaterThanEqual(uv,vec2(0.0))) && all(lessThanEqual(uv,vec2(1.0)))) {
		vec4 art = texture(face,uv);
		float fade = (1.0 - smoothstep(0.78,1.0,uv.y)) * smoothstep(0.0,0.05,min(uv.x,1.0-uv.x));
		color = mix(color,art.rgb,art.a * fade);
	}
	if (shouting) {
		float flare = 0.82 + 0.18 * sin(age * 8.0);
		color += tint * flare * (0.12 + 0.46 * smoothstep(0.65,1.0,ray) * smoothstep(0.18,0.42,r));
		color += vec3(1.0,0.74,0.34) * impact * impact * (0.17 + 0.36 * smoothstep(0.15,0.4,r));
	}
	if (silenced) {
		float mono = dot(color,vec3(0.299,0.587,0.114));
		color = vec3(0.35,0.40,0.55) * mono + vec3(0.01,0.012,0.035);
		color += vec3(0.84,0.94,1.0) * impact * impact;
	} else {
		color *= live ? (selected || shouting ? 1.0 : 0.76) : 0.14;
	}
	if (selected && live) { color += tint * 0.58 * exp(-seam*50.0); }
	if (seam < 0.012) { color = ink; }
	if (seam < 0.005) { color = selected ? vec3(1.0,0.52,0.12) : tint * 0.72; }
	ALBEDO = color;
}
