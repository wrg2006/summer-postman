// Metres on the globe. Both the froxel pass and the compatibility
// integrator use this field. Movement belongs to the air, not the camera.
uniform sampler3D eddies : filter_linear, repeat_enable;
uniform float radius;
uniform float seconds;
uniform vec4 climate;
uniform vec3 observer;

float vapor_density(vec3 p,float distance_to_eye){
	float h=length(p)-radius;
	if(h>16. || h<-.65)return 0.;
	float near_eye=smoothstep(3.,8.8,distance_to_eye);
	float horizon=smoothstep(6.,26.,distance_to_eye);
	vec3 wind=vec3(.84,-.18,.37)*seconds;
	vec3 q=p-wind;
	vec4 broad=textureLod(eddies,q/103.,0.);
	vec4 fine=textureLod(eddies,(p-wind*1.28)/39.+.105*broad.arg,0.);
	float bank=smoothstep(.387,.606,.56*broad.r+.24*broad.a+.2*fine.r);
	float lift=1.45+bank*4.2+2.8*(fine.a-.52);
	float billow=1.-smoothstep(.3,lift,h);
	float veil=1.-smoothstep(2.1,12.+bank*4.,h);
	float swirls=.62+.79*smoothstep(.22,.73,fine.r);
	float fog=swirls*(billow*(.016+.155*bank)+veil*(.007+.072*horizon));
	float rain=swirls*(.008*billow+.018*horizon*veil)*(.68+.68*bank);
	float dusk=billow*(.002+.004*bank);
	return near_eye*(fog*climate.w+rain*climate.x+dusk*climate.z);
}
