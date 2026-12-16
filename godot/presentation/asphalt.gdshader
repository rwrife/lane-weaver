shader_type spatial;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float odometer;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz - vec2(0., odometer);
	vec3 grit = texture(aggregate, p * .29).rgb;
	float fleck = texture(aggregate, p * 1.4).g;
	float wheelways = 1.-smoothstep(.06, .3, abs(abs(mod(p.x+1.6,3.2)-1.6)-.78));
	float patch = texture(aggregate, p*.038).r;
	vec3 road = grit * vec3(.79,.76,.72) * (.79 + .34*patch + .12*fleck - .18*wheelways);
	float aa = max(.015, fwidth(p.x));
	float stripes = 1.-smoothstep(.059-aa, .059+aa, abs(abs(p.x)-1.6));
	stripes *= 1.-smoothstep(2.-fwidth(p.y),2.+fwidth(p.y),abs(mod(p.y+5.,10.)-5.));
	float curb = 1.-smoothstep(.07-aa,.07+aa,abs(abs(p.x)-5.20));
	float parking = step(5.4,abs(p.x))*(1.-smoothstep(.04,.04+fwidth(p.y),abs(mod(p.y,8.)-4.)));
	float crosswalk = step(7., mod(p.y+18.,96.))*step(mod(p.y+18.,96.),10.5)
			* smoothstep(.2,.25,abs(mod(p.x+.5,1.)-.5));
	float marking = clamp(max(max(stripes,crosswalk),max(curb,parking))*(.84+.16*fleck),0.,1.);
	vec2 cover = vec2(p.x-3.85,mod(p.y+26.,48.)-24.);
	float iron = 1.-smoothstep(.32,.33,length(cover));
	road = mix(road, vec3(.16,.155,.14)*(.65+.25*cos(length(cover)*145.)), iron);
	ALBEDO = mix(road,vec3(.62,.60,.50),marking*(.72+.24*fleck));
	ROUGHNESS = mix(.94-.12*wheelways,.72,marking);
	SPECULAR = .22;
}
