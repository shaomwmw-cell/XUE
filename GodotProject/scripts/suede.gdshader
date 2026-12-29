shader_type spatial;
uniform vec3 leather : source_color = vec3(1.0);
varying vec3 p;
uniform float press : hint_range(0.0,1.0)=0.;
void vertex(){
	p=VERTEX;
	float thumb=smoothstep(.018,.038,p.y)*smoothstep(-.012,.013,p.x)*(1.-smoothstep(-.016,.037,p.z));
	VERTEX+=vec3(-.021*press,.0115*press+.004*sin(press*3.14159),-.012*press)*thumb;
}
float hash(vec3 q){
	q=fract(q*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
void fragment(){
	float grain=hash(floor(p*890.))-.5;
	float nap=hash(floor(p*212.))-.5;
	float wear=smoothstep(.043,.061,length(p.xy));
		float theta=atan(-p.y,-p.x);
	float finger=(1.-smoothstep(-.046,-.024,p.x))*(1.-smoothstep(.04,.05,p.z));
	float seam=abs(sin(120.83*(p.z+.0024-.0014*sin(theta*2.4))));
	float thread=1.-smoothstep(.035,.104,abs(seam-.53));
	float stitches=thread*step(-.15,cos(theta*84.))*finger;
	float edge=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	ALBEDO=(vec3(.069,.049,.024)*stitches+leather*(.85+.2*wear+.29*grain+.08*nap+.25*edge))*vec3(.70,.75,.80);
	ROUGHNESS=.76-.15*wear+.1*grain;
	SPECULAR=.21;
	RIM=.06;
	RIM_TINT=.85;
}

