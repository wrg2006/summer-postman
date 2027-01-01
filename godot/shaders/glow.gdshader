shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float alpha;
uniform bool smoke;
void fragment(){
	ALBEDO=smoke ? vec3(.64,.61,.56) : COLOR.rgb*1.68;
	ALPHA=alpha*(smoke ? .42 : COLOR.a*.77);
}
