shader_type spatial;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
	float az=atan(p.x,p.z);
	float ribs=smoothstep(.91,.995,cos(12.*az));
	float reed=smoothstep(.55,.98,cos(p.y*273.));
	float fibre=sin(36.*az+sin(p.y*86.))*sin(230.*p.y);
	float light=(.94-.52*ribs-.22*reed+.045*fibre)*(1.-.73*pow(abs(p.y)*3.8,2.));
	ALBEDO=vec3(.71,.51,.32)*light;
	EMISSION=vec3(1.,.66,.32)*light*1.07;
	ROUGHNESS=.95;
}
