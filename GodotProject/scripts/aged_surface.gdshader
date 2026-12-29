shader_type spatial;
// World-space wear layered over the existing scanned materials.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint:source_color;
uniform float period=2.0;
uniform bool wall=false;
varying vec3 pos;
varying vec3 axis;
float h(vec2 p){
	vec3 q=fract(p.xyx*vec3(.11369,.13787,.09987));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
float n(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1.,0.)),f.x),mix(h(i+vec2(0.,1.)),h(i+vec2(1.)),f.x),f.y);
}
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=abs(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec2 p=wall?vec2(axis.x>axis.z?pos.z:pos.x,-pos.y):pos.xz;
	vec2 uv=p/period;
	float blot=n(p*.77)*.49+n(p*2.61)*.3+n(p*9.16)*.14+n(p*28.63)*.07;
	float wet=smoothstep(.53,.76,blot);
	float wear=n(p*vec2(48.,3.9));
	vec3 color=texture(albedo_map,uv).rgb*tint.rgb;
	if(wall){
		float stain=(1.-smoothstep(1.04,1.56+0.39*blot,pos.y))*(0.4+0.6*wear);
		stain+=smoothstep(2.7,3.64,pos.y)*wet;
		color*=mix(vec3(1.),vec3(.63,.48,.34),clamp(stain,0.,1.));
	}
	ALBEDO=color*mix(.95, .64,wet)*(.84+.26*blot);
	ROUGHNESS=clamp(texture(rough_map,uv).r*(wall?.98:.88)-wet*(wall?.06:.23),wall?.55:.27,1.);
	SPECULAR=wall?.19:.32;
	NORMAL_MAP=texture(normal_map,uv).rgb;
	NORMAL_MAP_DEPTH=wall?.52:.42;
	AO=texture(ao_map,uv).r;
	AO_LIGHT_AFFECT=.52;
}
