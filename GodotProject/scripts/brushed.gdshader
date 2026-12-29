shader_type spatial;
varying vec3 v;
void vertex(){ v=VERTEX; }
float noise(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.11369,.13787,.09987));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
void fragment(){
	vec2 p=v.xy;
	float lines=noise(floor(p*vec2(760.,2.)));
	float scuff=noise(floor(p*vec2(9.,193.)))*smoothstep(.07,.39,abs(p.x))*(1.-smoothstep(-1.,-.4,p.y));
	float stain=.09*sin(p.x*16.+sin(p.y*4.))+.12*noise(floor(p*vec2(86.,3.)));
	float oil=(1.-smoothstep(-1.36,-.86+stain,v.y))*.36;
	vec3 base=vec3(.288,.334,.296)*(.91+.19*lines+.24*scuff-.5*stain);
	ALBEDO=mix(base,vec3(.098,.062,.039),oil);
	ROUGHNESS=.43+stain+.12*scuff+.15*oil;
	METALLIC=.52;
	SPECULAR=.39;
	NORMAL_MAP=vec3(.5+.045*(lines-.5),.5,1.);
}
