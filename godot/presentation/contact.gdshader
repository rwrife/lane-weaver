shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

void fragment() {
	vec2 edge = abs(UV * 2. - 1.);
	ALBEDO = vec3(.009,.011,.013);
	ALPHA = .74 * (1. - smoothstep(.23,1.,length(edge * edge)));
}
