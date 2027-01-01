shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords;
uniform float seconds;
uniform vec3 origin;
uniform mat3 horizon;
uniform vec4 climate;
uniform int kind;
uniform float driving;
varying vec4 tint;

void vertex(){
	vec4 k=INSTANCE_CUSTOM;
	float t=seconds;
	vec3 eye=CAMERA_POSITION_WORLD;
	vec3 axis=horizon[1];
	vec3 wind=normalize(horizon[0]-.37*horizon[2]);
	vec3 x=INV_VIEW_MATRIX[0].xyz;
	vec3 y=INV_VIEW_MATRIX[1].xyz;
	vec2 axis_uv=UV-vec2(.5);
	vec3 pivot=origin;
	float night=climate.y;
	float wet=climate.x;
	if(kind==2){
		// A moving line is a thin tapered ribbon, bent twice along its length.
		float u=UV.x;
		float phase=fract(.147*t+k.x);
		float flow=phase*41.-20.+u*(3.3+6.8*k.z);
		float lift=sin(1.7*TAU*u+k.z*45.+t*.42);
		float curl=.27*sin(flow*.39+k.y*19.+t*.26)+.123*lift;
		pivot=origin+wind*flow+horizon[2]*(k.y*32.-16.)+axis*(k.w*3.71+.38+curl);
		float taper=sin(PI*u);
		VERTEX=pivot+y*axis_uv.y*.027*taper;
		tint=vec4(1.,.957,.824,.468*sin(PI*phase)*taper*(1.-night*.73)*(1.-wet*.76)*(1.-climate.w*.88)*smoothstep(2.7,5.,length(eye-pivot)));
	}else{
		float f=fract(t*(1.78+.55*k.x)+k.y);
		float side=k.z<.5?-1.:1.;
		float height=.099+.58*sin(f*PI)*(.29+.71*k.w);
		float angle=f*13.+k.w*25.;
		vec3 dir=(cos(angle)*x+sin(angle)*y);
		pivot=origin+horizon*vec3(side*(.867+f*(.49+.44*k.x)),height,-.38+2.5*f*k.w);
		VERTEX=pivot+(dir*axis_uv.x*.118+cross(dir,normalize(eye-pivot))*axis_uv.y*.045)*(1.-f*.713);
		tint=vec4(mix(vec3(.186,.447,.025),vec3(.68,.882,.118),k.x)*(.99-night*.71),driving*(1.-smoothstep(.78,1.,f)));
	}
}
void fragment(){
	float a=tint.a;
	vec2 u=UV-.5;
	if(kind==3) a*=1.-smoothstep(.37,.5,length(u));
	ALBEDO=tint.rgb; ALPHA=clamp(a,0.,1.);
}
