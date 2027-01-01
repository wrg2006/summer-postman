// The CPU stamp and both rendering passes address the same spherical map.
// Each layer contains a one-texel gutter copied from its neighbours.
uniform sampler2DArray cut : repeat_disable, filter_linear;
uniform vec2 cut_grid;
float cut_at(vec2 uv){
	float size=float(textureSize(cut,0).x)-2.;
	float pole=.5/(cut_grid.y*size);
	vec2 grid=vec2(fract(uv.x),clamp(uv.y,pole,1.-pole))*cut_grid;
	vec2 tile=floor(grid);
	vec2 coord=(fract(grid)*size+1.)/(size+2.);
	return textureLod(cut,vec3(coord,tile.x+tile.y*cut_grid.x),0.).r;
}
