shader_type spatial;
uniform vec3 fabric : source_color = vec3(1.0);
render_mode cull_disabled;
uniform bool glove=false;
varying vec3 model_pos;
void vertex(){model_pos=VERTEX;}
float hash(vec3 p){
	p=fract(p*vec3(.1031,.11369,.13787));
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
void fragment(){
	vec3 p=model_pos;
	float freq=glove? 680.:530.;
	float grain=hash(floor(p*freq))-.5;
	float thread=sin((p.x+p.z)*2300.)*sin((p.y+p.z*.32)*2770.);
	float warp=sin(148.*p.z+sin(p.y*97.)+sin(p.x*21.));
	float near_detail=1.-smoothstep(.001,.004,length(fwidth(p)));
	float bump=(grain*.27+thread*.12)*near_detail;
	vec3 base=glove?vec3(.115,.077,.056):fabric;
	float edge=pow(1.-max(dot(VIEW,NORMAL),0.),3.);
	float dye=glove?(.82+.15*warp+.24*edge):(.95+.035*warp);
	ALBEDO=base*dye*(1.+bump);
	ROUGHNESS=clamp((glove?.68:.88)-bump*.4,.45,1.);
	SPECULAR=glove?.26:.18;
	RIM=glove?.07:.095;
	RIM_TINT=.84;
}

