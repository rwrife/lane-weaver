shader_type spatial;
uniform sampler2D atlas : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool shop = false;
varying vec3 meters;
varying vec3 side;
varying vec4 tint;

void vertex() {
	meters = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	side = NORMAL;
	tint = COLOR;
}

void fragment() {
	float across = abs(side.x) > .5 ? meters.z * -sign(side.x) : meters.x * sign(side.z);
	float height = length(MODEL_MATRIX[1].xyz);
	vec2 uv = vec2(across/9.6, (.5*height-meters.y)/6.4);
	if (shop) {
		uv = vec2(fract(across/14.+.50)*.5, -meters.y/7.4+.25) + step(vec2(.5),tint.gb)*.5;
	}
	vec3 sample_color = texture(atlas,uv).rgb;
	ALBEDO = abs(side.y) > .5 ? vec3(.30,.30,.28) : sample_color*(shop ? vec3(tint.r) : tint.rgb);
	float glass = smoothstep(.025,.12,sample_color.b-sample_color.r);
	float band = fract(uv.y*2.);
	float reveal = smoothstep(0.,.12,band) * (1.-smoothstep(.92,1.,band));
	if (!shop) {
		ALBEDO *= .79+.21*reveal;
		float glint = pow(1.-abs(dot(NORMAL,VIEW)),3.);
		ALBEDO += vec3(.055,.088,.12)*glass*glint;
	}
	// Some rooms already have their lights on.
	vec2 room = floor(vec2(across/2.4,uv.y*2.)) + floor(tint.rg*97.);
	float lit = shop ? 0. : step(.8,fract(sin(dot(room,vec2(12.99,78.23)))*4375.5))*.9;
	EMISSION = vec3(1.,.6,.26)*glass*lit*step(abs(side.y),.5)*dot(sample_color,vec3(1.1));
	ROUGHNESS = mix(.82,.26,glass);
	METALLIC = .2*glass;
}
