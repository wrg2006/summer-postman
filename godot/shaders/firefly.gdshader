shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec4 light_data;
varying float proximity;
void vertex(){
	light_data=INSTANCE_CUSTOM;
	vec3 center=MODEL_MATRIX[3].xyz;
	proximity=smoothstep(.22,.82,distance(center,CAMERA_POSITION_WORLD));
	if(UV.x<1.5){
		// Only the soft optical halo faces the lens. Its center is the abdomen.
		float width=(.29+.21*light_data.r)*(.86+.38*light_data.g);
		vec3 offset=(INV_VIEW_MATRIX[0].xyz*VERTEX.x+INV_VIEW_MATRIX[1].xyz*VERTEX.y)*width;
		VERTEX=transpose(mat3(MODEL_MATRIX))*offset;
	}else if(UV.x<2.5){
		VERTEX.y+=abs(VERTEX.x)*(.86*light_data.b-.3);
	}
}
void fragment(){
	vec3 hue=mix(vec3(1.,.70,.16),vec3(.62,1.,.19),light_data.g);
	float pulse=light_data.r;
	float a=light_data.a*proximity;
	if(UV.x<1.5){
		vec2 v=UV-.5;
		float r2=dot(v,v);
		float halo=.19*exp(-r2*22.)+.35*exp(-r2*107.);
		float glow=exp(-r2*600.);
		ALBEDO=hue*(1.45+1.48*glow)+vec3(.26)*glow;
		a*=min(1.,pulse*(halo+1.15*glow));
	}else if(UV.x<2.5){
		ALBEDO=vec3(.37,.42,.29)+hue*.21*pulse;
		a*=.45;
	}else if(UV.x<3.5){
		ALBEDO=(hue+vec3(.32,.26,.15))*(.14+3.85*pulse);
	}else{
		ALBEDO=vec3(.048,.044,.016);
	}
	ALPHA=a;
}
