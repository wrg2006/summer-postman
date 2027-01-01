shader_type spatial;
render_mode cull_disabled,unshaded,depth_draw_never,fog_disabled;
uniform sampler2D cloud_image : filter_linear, repeat_disable;
uniform bool overview;
uniform float fade;
uniform float sky_aspect=1.;
void vertex(){
	// Behind opaque terrain during driving, above the globe on the map.
	POSITION=vec4(VERTEX.xy,overview?1.:CLIP_SPACE_FAR,1.);
}
void fragment(){
	vec2 tap=.55/vec2(textureSize(cloud_image,0));
	vec2 uv=SCREEN_UV;
	uv.x=.5+(uv.x-.5)*VIEWPORT_SIZE.x/(VIEWPORT_SIZE.y*sky_aspect);
	vec4 data=texture(cloud_image,uv)*.32;
	data+=.17*(texture(cloud_image,uv+tap)+texture(cloud_image,uv-tap));
	tap.x=-tap.x;
	data+=.17*(texture(cloud_image,uv+tap)+texture(cloud_image,uv-tap));
	vec3 radiance=data.rgb/max(.004,data.a);
	ALBEDO=OUTPUT_IS_SRGB?pow(max(vec3(0.),radiance),vec3(.49)):radiance;
	// Close the last two percent of the integral before blending over
	// HDR stars. Preserve the faint translucent fringe around each cloud.
	float opacity=mix(data.a,1.,smoothstep(.91,.98,data.a));
	ALPHA=opacity*fade;
}
