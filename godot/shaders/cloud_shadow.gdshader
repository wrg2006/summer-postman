shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cloud_medium.gdshaderinc"

// Orthographic solar transmittance. Texels share the same orbit, erosion,
// altitude profile and weather as camera rays.
void fragment(){
	vec2 xy=(UV*2.-1.)*extent;
	float r2=dot(xy,xy);
	vec3 ray=sun_frame[2];
	vec3 origin=sun_frame*vec3(xy,0.);
	float near_t=sqrt(max(0.,(radius+BASE)*(radius+BASE)-r2));
	float far_t=sqrt(max(0.,(radius+TOP)*(radius+TOP)-r2));
	float stride=(far_t-near_t)/22.;
	float depth=0.;
	for(int i=0;i<22;i++){
		vec3 pos=origin+ray*(near_t+(float(i)+.5)*stride);
		depth+=sample_field(pos,air_mass(normalize(pos)),false).x*stride;
		if(depth>48.)break;
	}
	COLOR=vec4(vec3(exp(-depth*.088)),1.);
}