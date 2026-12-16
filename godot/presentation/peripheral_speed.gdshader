shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform float pace = 0.;

void fragment() {
	vec2 direction = SCREEN_UV - vec2(.5,.32);
	float edge = smoothstep(.19,.51,abs(direction.x));
	vec2 sweep = direction * edge * pace * .018;
	vec3 color = texture(frame,SCREEN_UV).rgb * .32;
	color += texture(frame,SCREEN_UV-sweep*.25).rgb * .25;
	color += texture(frame,SCREEN_UV-sweep*.50).rgb * .19;
	color += texture(frame,SCREEN_UV-sweep*.75).rgb * .14;
	color += texture(frame,SCREEN_UV-sweep).rgb * .10;
	COLOR = vec4(color,1.);
}
