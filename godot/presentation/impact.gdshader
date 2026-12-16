shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float age;
instance uniform float seed_offset;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.103,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 u = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),u.x),
			   mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),u.x),u.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	vec2 uv = UV*2.-1.;
	vec2 p = uv*2.4 + vec2(seed_offset*12.,age*2.8);
	float billow = noise_at(p)*.54 + noise_at(p*2.17)*.26 + noise_at(p*4.32)*.13 + noise_at(p*9.7)*.07;
	float density = 1.-length(uv) + (billow-.68)*.91;
	float heat = clamp(density*.81+billow*.91+.32-age*1.93,0.,1.);
	vec3 smoke = vec3(.027,.024,.023) * (.6+billow*3.);
	vec3 flame = mix(vec3(1.5,.046,.003),vec3(4.,.98,.026),smoothstep(.35,.88,heat));
	flame = mix(flame,vec3(5.,2.45,.71),smoothstep(.88,1.,heat));
	ALBEDO = mix(smoke,flame,smoothstep(.16,.52,heat));
	ALPHA = smoothstep(.025,.34,density) * (1.-smoothstep(.85,1.,length(uv)))
		* (1.-smoothstep(.46,2.22,age)) * mix(.46,.99,heat);
}
