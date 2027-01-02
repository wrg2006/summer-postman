shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float strength;
uniform float band;

void fragment() {
	// Screen-space tilt shift for Web/Compatibility. Keep the driving lane readable.
	float far_blur = smoothstep(band, .49, .545 - SCREEN_UV.y);
	float near_blur = smoothstep(band + .07, .54, SCREEN_UV.y - .545);
	float radius = strength * (far_blur * .013 + near_blur * .006);
	float lod = log2(max(1., radius * .65 / SCREEN_PIXEL_SIZE.y));
	vec2 tap = radius * vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.) * .32;
	vec3 color = textureLod(scene, SCREEN_UV + tap, lod).rgb;
	color += textureLod(scene, SCREEN_UV - tap, lod).rgb;
	tap.x = -tap.x;
	color += textureLod(scene, SCREEN_UV + tap, lod).rgb;
	color += textureLod(scene, SCREEN_UV - tap, lod).rgb;
	COLOR = vec4(color * .25, 1.);
}
