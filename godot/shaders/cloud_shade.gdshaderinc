#include "res://shaders/daylight.gdshaderinc"
// A travelling shadow in metres. The ground, buildings and individual tufts
// sample the same low-frequency field, including across the globe's seam.
global uniform float cloud_cover;
uniform bool volume_shadows=false;
uniform sampler2D cloud_projection : filter_linear, repeat_disable;
uniform mat3 to_shadow;
float cloud_shade(vec3 p,float t,vec4 climate,float night){
	if(cloud_cover<=0.)return 1.;
	if(volume_shadows){
		vec2 uv=(to_shadow*p).xy+.5;
		float transmission=textureLod(cloud_projection,uv,0.).r;
		return 1.-.39*cloud_cover*(1.-transmission)*(1.-night)*(1.-.62*climate.x);
	}
	vec2 wind=vec2(.71,-.247)*t;
	vec2 v=vec2(p.x+.384*p.y,p.z-.572*p.y)-wind;
	float broad=sin(.137*v.x+sin(.104*v.y))*.43+sin(.247*v.y+.12*v.x)*.34;
	float edge=sin(.315*v.x-.159*v.y+.78*sin(.328*v.y))*.151;
	edge+=sin(.721*v.y-.485*v.x+.581*cos(.831*v.x))*.074;
	return 1.-.29*cloud_cover*smoothstep(.22,.79,broad+edge)*(1.-.87*climate.x)*(1.-.85*night)*(1.-.69*climate.w);
}
