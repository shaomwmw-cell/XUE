shader_type spatial;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void fragment() {
	vec2 p = vec2(world.x+world.z,world.y);
	float grime = grain(floor(p*260.0));
	float streak = grain(floor(p*vec2(140.,2.)));
	float top = smoothstep(1.05,2.28,p.y);
	vec2 outside = p*vec2(1.8,2.7)+0.08*VIEW.xy;
	vec2 aperture = smoothstep(vec2(0.11),vec2(0.34),abs(fract(outside)-0.5));
	float lit = step(0.79,grain(floor(outside)))*(1.0-aperture.x)*(1.0-aperture.y);
	ALBEDO = vec3(0.055,0.094,0.106)*(0.72+0.38*grime);
	ROUGHNESS = 0.26+0.21*grime+0.08*streak;
	EMISSION = mix(vec3(0.003,0.008,0.011),vec3(0.035,0.069,0.101),top)*(0.65+0.25*grime+0.23*streak)+vec3(0.19,0.145,0.075)*lit;
}
