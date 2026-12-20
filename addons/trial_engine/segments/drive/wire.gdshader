shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 neon : source_color;
void fragment() {
	vec2 d = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(.001));
	float edge = min(d.x, d.y);
	float line = 1.0 - smoothstep(.25, 1.25, edge);
	ALBEDO = vec3(.018,.008,.065) + neon.rgb * (.085 + .5 * exp(-edge*.65) + line) + vec3(.42)*line;
}
