shader_type spatial;
render_mode cull_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap;
varying vec3 crown_normal;

void vertex() {
	// Round the light across the canopy rather than shading flat overlapping cards.
	vec3 radial = mat3(MODEL_MATRIX) * VERTEX;
	crown_normal = normalize(vec3(radial.x, .94 + radial.y * .5, radial.z));
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = .38;
	NORMAL = normalize(mat3(VIEW_MATRIX) * crown_normal);
	ALBEDO = leaf.rgb * COLOR.rgb;
	BACKLIGHT = ALBEDO * .34;
	ROUGHNESS = .91;
	SPECULAR = .16;
}
