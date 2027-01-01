// Same elevation curve as Weather.night_at. The W flag disables spatial
// variation for fixed-time portraits.
global uniform bool planet_map;
global uniform vec4 planet_sun;
float local_night(vec3 p,float observer){
	float elevation=dot(normalize(p),planet_sun.xyz);
	return mix(observer,1.-smoothstep(-.54,.014,elevation),planet_sun.w);
}

// The engine has one ambient probe for the view. Compensate its sky fill
// across the terminator, especially when both hemispheres fit in the map.
vec3 local_fill(float here,float observer){
	vec3 night_tint=vec3(.235,.367,.63);
	if(planet_map){
		vec3 shade=mix(vec3(1.22,1.12,1.),vec3(.067,.11,.31),here);
		return shade+vec3(.84,.185,.028)*4.*here*(1.-here);
	}
	return mix(vec3(1.),night_tint,here)/mix(vec3(1.),night_tint,observer);
}
