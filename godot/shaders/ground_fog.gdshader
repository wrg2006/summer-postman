shader_type fog;
#include "res://shaders/mist_density.gdshaderinc"
uniform vec3 diffuse;
void fog(){
	float dist=distance(observer,WORLD_POSITION);
	// Leave the near field clear and soften the last slice before the fog grid ends.
	DENSITY=vapor_density(WORLD_POSITION,dist)*(1.-smoothstep(48.,62.,dist));
	ALBEDO=mix(vec3(.68,.79,.84),vec3(.56,.66,.76),climate.x);
	EMISSION=diffuse*(.24+.1*climate.w);
}
