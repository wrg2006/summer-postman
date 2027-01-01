shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
#include "res://shaders/mist_density.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 diffuse;
uniform vec3 sun_direction;
uniform int steps;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}
void fragment(){
	float z=textureLod(scene_depth,SCREEN_UV,0.).r;
	vec3 ndc=vec3(SCREEN_UV*2.-1.,OUTPUT_IS_SRGB?z*2.-1.:z);
	vec4 v=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 point=v.xyz/max(v.w,1.e-6);
	float dist=min(59.,length(point));
	vec3 ray=mat3(INV_VIEW_MATRIX)*normalize(point);
	float delta=max(0.,dist-2.6)/float(steps);
	float depth=0.;
	float offset=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	for(int i=0;i<15;i++){
		if(i>=steps || depth>4.8 || delta<=0.)break;
		float t=2.6+(float(i)+.45+.18*offset)*delta;
		depth+=delta*vapor_density(observer+ray*t,t);
	}
	float forward=pow(max(dot(ray,sun_direction),0.),7.);
	vec3 color=diffuse*(.88+.185*forward*(1.-climate.y));
	ALBEDO=OUTPUT_IS_SRGB?pow(color,vec3(.50)):color;
	ALPHA=1.-exp(-depth);
}
