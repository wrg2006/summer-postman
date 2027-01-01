shader_type spatial;
#include "res://shaders/cut_map.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords;
uniform float seconds;
uniform float radius;
uniform vec4 climate;
uniform bool splash;
uniform float reach;
uniform vec3 wind;
uniform float flash;
varying vec4 tint;

// Hash integer sector indices and the immutable stream ID. The order in
// which a MultiMesh presents the visible sectors changes with the camera.
vec3 stream_seed(vec3 s){
	vec3 p=fract((s+vec3(.74,.43,.98))*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yxz+33.33);
	return fract((p.xxy+p.yxx)*p.zyx);
}
void vertex(){
	vec4 sector=INSTANCE_CUSTOM;
	vec3 key=stream_seed(vec3(sector.xy,UV2.x));
	float speed=.47+.24*key.y;
	float clock=key.x+seconds*speed;
	float generation=floor(clock)-(splash?1.:0.);
	float phase=fract(clock);
	vec3 drop=stream_seed(key*37.+vec3(generation,0.,-generation));
	// Meadow rects are (column, row, column_count, row_count), not UVs.
	// Use the same normalization as the grass, including the short polar rows.
	vec2 coord=(sector.xy+drop.xy)/sector.zw;
	float a=(coord.x-.5)*TAU;
	float b=(coord.y-.5)*PI;
	vec3 up=vec3(sin(b),cos(b)*cos(a),-cos(b)*sin(a));
	vec3 impact=up*(radius+.009);
	vec2 uv=UV-.5;
	vec3 eye=CAMERA_POSITION_WORLD;
	float wet=climate.x;
	float night=climate.y;
	float amount=smoothstep(0.,.28,wet-.65*key.z)*(.48+.52*wet);
	vec3 light=mix(vec3(.82,.93,1.05),vec3(.26,.44,.76),night);
	light+=flash*vec3(.40,.51,.67);
	if(splash){
		float t=phase/speed;
		float d=distance(eye,impact);
		float visibility=amount*(1.-smoothstep(10.,17.,d));
		// Rings lie flat on soil. The secondary spray rises from either
		// the short stubble or the tips of standing grass, then falls back.
		vec3 front=vec3(0.,-sin(a),-cos(a));
		vec3 side=cross(front,up);
		if(UV2.y<.5){
			float age=clamp(t/(.32+.14*drop.z),0.,1.);
			float width=(.025+.27*age)*(.72+.41*key.x);
			VERTEX=impact+(side*uv.x+front*uv.y)*width;
			tint=vec4(light,.65*visibility*(1.-age)*(1.-age*.48));
		}else if(t<.335 && visibility>.001){
			float spin=drop.z*TAU+UV2.y*2.65;
			vec3 along=cos(spin)*side+sin(spin)*front;
			float v=1.+.62*fract(key.x+UV2.y*.46);
			float height=t*(v-4.9*t);
			visibility*=1.-smoothstep(.08,v/4.9,t);
			float tips=(.16+.17*key.z)*(1.-smoothstep(.12,.72,cut_at(coord)));
			vec3 arc=impact+up*(tips+height)+along*t*(.32+.43*key.z);
			float size=.012+.016*drop.z;
			VERTEX=arc+size*(along*uv.x+up*uv.y*(1.+abs(v-9.8*t)));
			tint=vec4(light*1.14,visibility*.73);
		}else{
			tint=vec4(0.);
			VERTEX=impact;
		}
	}else{
		// The projected wind acts in the tangent plane of each drop.
		// All trajectories terminate at the exact point replayed above.
		vec3 breeze=wind-up*dot(wind,up);
		float gust=.84+.14*key.y+.16*sin(dot(impact,vec3(.17,.21,-.09))-seconds*1.45);
		vec3 path=up*23.5-breeze*(3.4*gust);
		vec3 pivot=impact+path*(1.-phase);
		vec3 down=-normalize(path);
		float d=distance(eye,pivot);
		vec3 across=cross(down,eye-pivot);
		across/=max(.0001,length(across));
		float visibility=smoothstep(.52,1.68,d)*(1.-smoothstep(reach*.57,reach,d));
		visibility*=smoothstep(0.,.13,phase);
		float heavy=smoothstep(.47,.88,key.z);
		// Keep distant strands at least one pixel wide at reduced resolution.
		// Close drops retain a separate, wider core, with a tapered tail.
		float pixel=2.*d/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]));
		float width=mix(.005,.010,heavy)+min(.038,max(.00155*d,1.38*pixel));
		float streak=(.18+.16*key.y+.19*heavy)*(.72+.46*drop.z);
		VERTEX=pivot+down*uv.y*streak+uv.x*across*width;
		float shine=(.32+.35*heavy)*(.79+.42*drop.z)*(1.-.30*night);
		tint=vec4(light,amount*shine*visibility);
	}
	if(tint.a<.001)VERTEX=impact;
}
void fragment(){
	vec2 u=UV-.5;
	float alpha=tint.a;
	if(splash){
		float r=length(u);
		float edge=clamp(fwidth(r)*.6,.025,.074);
		if(UV2.y<.5){
			float ring=1.-smoothstep(.004,edge+.017,abs(r-.39));
			float echo=1.-smoothstep(.003,edge+.012,abs(r-.267));
			// Alternating bright and dim arcs suggest broken reflections.
			float glint=smoothstep(.05,.27,abs(dot(u,vec2(.72,.69))));
			alpha*=ring*(.46+.61*glint)+.28*echo*(1.-.68*glint);
		}else{
			alpha*=1.-smoothstep(.13,.5,r);
		}
	}else{
		float taper=smoothstep(-.5,.38,u.y);
		float ridge=1.-smoothstep(.03,.31+.18*taper,abs(u.x));
		alpha*=ridge*(.32+.68*taper)*(1.-smoothstep(.24,.50,abs(u.y)));
	}
	ALBEDO=tint.rgb;
	ALPHA=clamp(alpha,0.,1.);
}
