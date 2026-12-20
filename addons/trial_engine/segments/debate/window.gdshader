shader_type spatial;
render_mode unshaded, cull_disabled;

uniform bool focus = false;

// Fluted glass, brass inlay and a sunburst above the witness stand.
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.44)) * vec2(4.6, 5.5);
	float x = abs(p.x);
	float r = length(p);
	float a = atan(x, -p.y);
	float ray = cos(a * 36.0);
	float flute = fract(x * 5.0);
	vec3 ink = vec3(0.006, 0.009, 0.029);
	vec3 brass = vec3(0.78, 0.43, 0.13);
	vec3 glass = mix(vec3(0.011, 0.035, 0.088), vec3(0.032, 0.34, 0.44), exp(-r*r*0.6));
	vec3 color = glass * (0.58 + 0.26 * step(0.0, ray) + 0.16 * flute);
	color += vec3(0.08,0.19,0.22) * pow(max(ray,0.0), 32.0);
	float arch = length(vec2(x,min(p.y,0.0)));
	if (arch > 1.65) {
		color = ink * (1.0 + flute);
	}
	if (abs(arch-1.64)<0.018 || abs(arch-1.71)<0.006 || abs(r-1.12)<0.008 || abs(r-1.18)<0.017) {
		color = brass * (0.65 + 0.35 * ray);
	}
	if (x > 1.82 && x < 2.12) {
		color = mix(ink, vec3(0.085,0.14,0.23), flute);
		if (x < 1.84 || x > 2.10) { color = brass; }
	}
	if (focus) {
		color = mix(color, vec3(0.0, 0.75, 0.65), 0.16 + 0.10 * step(0.0, ray));
	}
	ALBEDO = color * (1.0 - smoothstep(0.7,2.9,abs(p.y)));
}
