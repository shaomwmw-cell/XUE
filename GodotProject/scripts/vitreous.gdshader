shader_type spatial;
// Period glazed tiles. Stable grout width and grime in world coordinates even at corner returns.
varying vec3 p;
varying vec3 norm;
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	norm=abs(MODEL_NORMAL_MATRIX*NORMAL);
}
float h(vec2 q){
	vec3 v=fract(q.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 q){
	vec2 a=floor(q),b=smoothstep(vec2(0.),vec2(1.),fract(q));
	return mix(mix(h(a),h(a+vec2(1.,0.)),b.x),mix(h(a+vec2(0.,1.)),h(a+1.),b.x),b.y);
}
void fragment(){
	vec2 q=vec2(norm.x>norm.z?p.z:p.x,p.y);
	vec2 uv=q/.15;
	vec2 tile=floor(uv);
	vec2 dist=abs(fract(uv)-.5);
	float seam=.5-max(dist.x,dist.y);
	float w=clamp(fwidth(seam),.001,.22);
	float enamel=smoothstep(.014-w,.014+w,seam);
	float aging=noise(q*vec2(2.6,1.6))*.62+noise(q*vec2(17.,3.))*.28+noise(q*130.)*.1;
	float stain=smoothstep(.47,.82,aging)*(.42+.58*(1.-smoothstep(.03,.55,p.y)));
	float chip=smoothstep(.68,.84,noise(q*68.))*smoothstep(.82,.96,h(tile))*(1.-smoothstep(.0,.185,seam));
	enamel*=1.-chip;
	vec3 bisque=mix(vec3(.23,.34,.286),vec3(.36,.448,.376),h(tile)*.62+aging*.38);
	bisque*=mix(vec3(1.),vec3(.54,.39,.26),stain);
	ALBEDO=mix(vec3(.089,.102,.09),bisque,enamel);
	ROUGHNESS=mix(.89,.36+.16*aging+.21*stain,enamel);
	SPECULAR=.37;
	vec2 slope=sign(fract(uv)-.5)*smoothstep(.46,.491,dist)*(1.-smoothstep(.49,.5,dist));
	NORMAL_MAP=vec3(.5+slope*.13*(1.-smoothstep(.025,.13,w)),1.);
}
