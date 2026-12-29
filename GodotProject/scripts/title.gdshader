shader_type canvas_item;
void fragment(){
	vec2 uv=UV;
	vec2 parallax=vec2(sin(TIME*0.125),cos(TIME*0.18))*0.003;
	vec3 c=texture(TEXTURE,uv*0.988+0.006+parallax).rgb;
	float vignette=smoothstep(0.19,0.73,length(uv-vec2(0.61,0.44)));
	float pulse = smoothstep(0.91,0.99,sin(TIME*0.63));
	float flicker = pulse * (0.13 + 0.12*sin(TIME*37.0));
	float light=0.975-flicker+0.024*sin(TIME*2.2)+0.01*sin(TIME*5.0);
	c*=mix(vec3(0.47,0.50,0.50),vec3(0.94,1.0,0.98),smoothstep(0.18,0.67,uv.x))*light;
	c=mix(c,vec3(0.014,0.036,0.042),0.73*(1.0-smoothstep(0.24,0.56,uv.x)));
	float shaft = 1.0-smoothstep(0.0,0.21,abs(uv.x-0.79+uv.y*0.09));
	c+=vec3(0.12,0.19,0.18)*shaft*(1.0-uv.y)*(1.0-3.0*flicker);
	c*=1.-0.77*vignette;
	c*=1.-0.52*smoothstep(0.78,1.,uv.y);
	float grain=fract(sin(dot(floor(uv*vec2(1280.,720.)),vec2(12.9898,78.233)))*43758.545);
	COLOR=vec4(c+vec3(0.008,0.013,0.016)+0.028*(grain-0.5),1.);
}
