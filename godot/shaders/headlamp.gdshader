shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

// A little bloom in front of each glass dome. The light stays attached to its
// socket. Seen from behind, the housing completely blocks the corona.
uniform float energy;
varying float facing;
void vertex(){
	vec3 world=MODEL_MATRIX[3].xyz;
	vec3 to_eye=normalize(CAMERA_POSITION_WORLD-world);
	facing=smoothstep(.03,.74,dot(-normalize(MODEL_MATRIX[2].xyz),to_eye));
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 d=(UV-.5)*2.;
	float r2=dot(d,d);
	vec3 glow=mix(vec3(1.,.42,.081),vec3(1.,.88,.54),exp(-r2*38.));
	ALBEDO=glow;
	ALPHA=clamp((.49*exp(-r2*24.)+.135*exp(-r2*4.8))*(1.-smoothstep(.53,1.,r2))*facing*energy,0.,1.);
}
