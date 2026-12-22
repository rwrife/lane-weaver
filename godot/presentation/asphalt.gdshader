shader_type spatial;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D repairs : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float odometer;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz - vec2(0., odometer);
	vec3 grit = texture(aggregate, p * .36).rgb;
	float fleck = texture(aggregate, p * 1.6).g;
	float patch = texture(repairs, vec2(p.x / 16. + .5, p.y / 32.)).r;
	float streak = texture(aggregate, p * vec2(.124,.007)).r;
	float track = abs(mod(p.x+1.6+.07*sin(p.y*.31),3.2)-1.6);
	float wheelways = 1.-smoothstep(.045,.34,abs(track-.78));
	float gutter = smoothstep(5.05,7.26,abs(p.x));
	float wear = smoothstep(.105,.29,grit.r*.65 + fleck*.35);
	vec3 road = mix(grit,vec3(.17),.35) * vec3(.74,.76,.77)
		* (.70 + .97*streak + .24*fleck - .23*wheelways - .23*gutter) * (.15 + 1.36*patch);
	road *= 1.-.38*smoothstep(7.0,7.25,abs(p.x));
	float aa = max(.015, fwidth(p.x));
	float stripes = 1.-smoothstep(.059-aa, .059+aa, abs(abs(p.x)-1.6));
	stripes *= 1.-smoothstep(2.-fwidth(p.y),2.+fwidth(p.y),abs(mod(p.y+5.,10.)-5.));
	float curb = 1.-smoothstep(.063-aa,.063+aa,abs(abs(p.x)-4.94));
	float parking = step(5.,abs(p.x))*(1.-smoothstep(.04,.04+fwidth(p.y),abs(mod(p.y,8.)-4.)));
	float junction = mod(-p.y,96.);
	float crosswalk = step(26.,junction)*step(junction,29.7)
			* smoothstep(.19,.22,abs(mod(p.x+.5,1.)-.5));
	float stop_line = step(24.,junction)*step(junction,24.34)*step(abs(p.x),4.97);
	float paint = max(stripes,max(curb,parking))*(1.-step(23.9,junction)*step(junction,30.));
	float marking = max(paint,max(crosswalk,stop_line)) * (.50+.47*wear) * smoothstep(.23,.61,patch);
	vec2 cover = vec2(p.x-3.85,mod(p.y+26.,48.)-24.);
	float radius = length(cover);
	float iron = 1.-smoothstep(.34,.36,radius);
	float lattice = sin(cover.x*95.)*cos(cover.y*95.);
	float grate = step(6.89,abs(p.x))*step(abs(mod(p.y,24.)-9.),.42);
	road = mix(road,vec3(.095,.083,.068)*(.89+.28*lattice+.18*cos(radius*146.)),iron);
	road = mix(road,vec3(.053+.036*sin(p.y*84.)),grate);
	ALBEDO = mix(road,vec3(.61,.60,.53),marking);
	// Polished wheel tracks catch the low sun ahead.
	ROUGHNESS = mix(.72-.15*wheelways-.14*iron-.12*(1.-patch)+.16*fleck,.6,marking);
	SPECULAR = .3;
}
