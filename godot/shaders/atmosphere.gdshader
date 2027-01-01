shader_type spatial;
#include "res://shaders/daylight.gdshaderinc"
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, blend_add;
uniform vec4 climate;
uniform vec4 sunlight;
uniform float solid_radius;
uniform float shell_radius;
void fragment(){
	float cosine=clamp(dot(VIEW,NORMAL),0.,1.);
	float altitude=shell_radius*sqrt(max(0.,1.-cosine*cosine))-solid_radius;
	float air=exp(-max(altitude,0.)*.59)*smoothstep(-8.,0.,altitude)*(1.-smoothstep(3.5,6.,altitude));
	vec3 ray=mat3(INV_VIEW_MATRIX)*NORMAL;
	float elevation=dot(ray,mix(sunlight.xyz,planet_sun.xyz,planet_sun.w));
	float lit=clamp(elevation*.58+.57,.08,1.);
	float night=local_night(ray,climate.y);
	float dusk=mix(climate.z,1.-smoothstep(.02,.32,abs(elevation)),planet_sun.w);
	vec3 c=mix(vec3(.19,.47,.815),vec3(.8,.967,1.13),lit);
	c=mix(c,vec3(1.31,.55,.16),dusk*.92);
	c=mix(c,vec3(.08,.22,.73),night);
	c=mix(c,vec3(.5,.6,.72),climate.x*.63*(1.-night));
	ALBEDO=c;
	ALPHA=air*(.144+.275*lit);
}
