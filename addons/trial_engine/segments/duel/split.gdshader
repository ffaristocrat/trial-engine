shader_type spatial;
render_mode cull_disabled, unshaded, depth_test_disabled, depth_draw_never, fog_disabled;
uniform sampler2D painting : source_color, filter_linear;
void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}
void fragment() {
	vec2 p = UV - 0.5;
	ALBEDO = texture(painting, vec2(UV.x, 1.0 - UV.y)).rgb * (0.98 - dot(p,p)*1.18);
	ALPHA = 1.0;
}
