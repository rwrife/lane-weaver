shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float power = 0.;

void fragment() {
	// UV.y runs from the hot nozzle to the tip of the cone.
	float along = clamp(UV.y * 2., 0., 1.);
	float flicker = .78 + .22 * sin(TIME * 71. + along * 9.) * sin(TIME * 43.);
	float body = pow(1. - along, 1.3) * flicker;
	ALBEDO = mix(vec3(1., .28, .04), vec3(.12, .3, .95), smoothstep(.45, 1., 1. - along)) * body * power * .85;
}