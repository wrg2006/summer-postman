shader_type spatial;
#include "res://shaders/daylight.gdshaderinc"
render_mode unshaded,cull_disabled,depth_draw_never;

uniform sampler2D rooms : filter_linear_mipmap, repeat_disable;
uniform sampler2D clouds : filter_linear_mipmap, repeat_disable;
global uniform float cloud_cover;
uniform sampler2D beads : filter_linear_mipmap, repeat_enable;
uniform float seconds;
uniform vec4 climate;
uniform vec4 sun;
varying vec3 ray;
varying vec3 world_normal;
varying vec3 vertical;
varying vec2 pane_size;

void vertex(){
	// Derive a tangent basis from each pane, including the tapered mill wall.
	vec3 x=normalize(cross(vec3(0.,1.,0.),NORMAL));
	vec3 y=cross(NORMAL,x);
	vec3 from_eye=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	ray=from_eye*(mat3(MODELVIEW_MATRIX)*mat3(x,y,-NORMAL));
	world_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);
	vertical=normalize(MODEL_MATRIX[1].xyz);
	pane_size=COLOR.rg*2.;
}

vec4 sample_room(vec2 tile,vec2 coord,float lod){
	vec2 border=vec2(.0015,.002)*exp2(lod);
	vec2 uv=tile+clamp(coord,border,1.-border);
	return textureLod(rooms,uv/vec2(3.,4.),lod);
}

// Ray-box intersection in unit room coordinates. +Z points into the room.
// Row 0 holds the back walls, rows 1/2 are independent mid and near props.
// The last row supplies side walls, floor and ceiling, even at grazing angles.
vec3 interior(vec2 start,vec2 slope,float room,float lod,float night,bool entry){
	vec2 extent=mix(vec2(0.),vec2(1.),step(vec2(0.),slope));
	vec2 times=abs(extent-start)/max(abs(slope),vec2(.00001));
	float z=min(1.,min(times.x,times.y));
	vec2 hit=start+z*slope;
	vec2 tile=entry?vec2(0.,3.):vec2(room,0.);
	vec2 uv=hit;
	if(z<1.){
		if(times.x<times.y){
			tile=vec2(0.,3.);
			uv=vec2(slope.x>0.?1.-z:z,hit.y);
		}else{
			tile=vec2(slope.y>0.?1.:2.,3.);
			uv=vec2(hit.x,z);
		}
	}
	vec3 col=sample_room(tile,uv,lod).rgb;
	float edge=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
	float ao=.65+.35*smoothstep(0.,.15,edge);
	ao*=.66+.34*smoothstep(.01,.48,z);
	if(times.y<min(times.x,1.) && slope.y>0.){
		float d=min(abs(z-.34),abs(z-.66));
		ao*=.53+.47*smoothstep(.01,.12,d);
	}
	col*=ao;
	vec2 far_uv=start+slope*.66;
	vec2 near_uv=start+slope*.34;
	vec4 furniture=sample_room(vec2(room,1.),far_uv,lod);
	vec4 props=sample_room(vec2(room,2.),near_uv,lod);
	if(!entry){
		col=mix(col,furniture.rgb,furniture.a*step(.66,z));
		col=mix(col,props.rgb,props.a*step(.34,z));
	}
	// Ambient occlusion in the corners, soft lamplight around the shade.
	vec2 lamp=near_uv-vec2(room==1.?.401:.599,.393);
	float light=exp(-dot(lamp,lamp)*29.)*step(.34,z);
	float bulb=light*smoothstep(.85,1.,col.r)*smoothstep(.5,.9,col.g);
	vec3 base=col*col;
	vec3 daylight=base*vec3(.59,.63,.71)*(.92-.34*climate.x);
	vec3 lit=base*vec3(1.92,1.39,.82)*(.68+.77*light)+vec3(1.,.48,.125)*(.052+light*.14+bulb*1.32);
	return mix(daylight,lit,night);
}

void fragment(){
	vec2 p=(UV-.5)*1.74;
	vec2 q=abs(p);
	float kind=round(UV2.x);
	bool lantern=kind==2.;
	float r=(kind==1.||lantern)?length(p):max(q.x,q.y);
	float aa=clamp(fwidth(r)*.66,.002,.085);
	float lod=clamp(log2(max(.001,length(fwidth(p*pane_size))*255.)),0.,5.6);
	// All panes share the same local dusk as the porch and its projected light.
	float elevation=dot(normalize(NODE_POSITION_WORLD),planet_sun.xyz);
	float night=mix(climate.y,1.-smoothstep(-.20,.055,elevation),planet_sun.w);
	float inside=1.-smoothstep(.496-aa,.496+aa,r);
	float soft=exp(-max(0.,r-.46)*8.)*(1.-smoothstep(.68,.86,r));
	vec3 eye=normalize(ray);
	vec3 lit=vec3(0.);
	if(inside>.001 && ray.z>0.){
		vec2 room_size=vec2(3.48,2.61)*(kind>=4.?.69:(kind>=1.?.80:1.));
		vec2 start=vec2(.5,.48)+p*pane_size*vec2(1.,-1.)/room_size;
		vec2 slope=eye.xy*vec2(.75,-1.)/max(.012,eye.z);
		vec3 drop=textureLod(beads,p*pane_size*1.85,lod).rgb;
		vec2 water=(drop.xy-.5)*drop.b*climate.x;
		start+=.034*water;
		if(kind==4.)start.x-=.095;
		lit=interior(start,slope,round(UV2.y),lod,night,kind==3.);
		// A pair of fabric curtains just inside the glass.
		vec2 fabric=p+vec2(slope.x,-slope.y)*.13;
		float fold=.52+.28*sin(fabric.x*89.)+.17*cos(fabric.x*167.);
		float gather=.366+.036*cos(fabric.y*6.)-.07*fabric.y;
		float curtain=smoothstep(gather-aa,gather+aa,abs(fabric.x));
		if(kind==0.)lit=mix(lit,vec3(1.,.64,.28)*(.36+fold)*(.48+.74*night),curtain*.90);
		// Reflection of the horizon, sky and sun grows towards grazing angles.
		vec3 tangent=normalize(cross(vertical,world_normal));
		vec3 normal=normalize(world_normal+(tangent*water.x+vertical*water.y)*.38);
		vec3 reflected=reflect(mat3(INV_VIEW_MATRIX)*(-VIEW),normal);
		float altitude=dot(reflected,vertical);
		float fresnel=.071+.91*pow(1.-clamp(eye.z,0.,1.),5.);
		vec3 sky=mix(vec3(.94,1.25,1.42),vec3(.16,.43,.85),smoothstep(0.,.75,altitude));
		if(cloud_cover>0.){
			float bearing=atan(dot(reflected,tangent),dot(reflected,world_normal));
			vec2 uv=vec2(fract(.41+bearing*.97-seconds*.012),.82-altitude*1.98);
			vec4 bank=textureLod(clouds,uv,min(7.,lod+1.));
			sky+=vec3(1.24,1.21,1.12)*bank.a*(.31+bank.r)*cloud_cover;
		}
		sky=mix(vec3(.135,.30,.095),sky,smoothstep(-.17,.055,altitude));
		sky=mix(sky,vec3(.54,.65,.75),climate.x*.76);
		vec3 source=mix(sun.xyz,planet_sun.xyz,planet_sun.w);
		float sunlight=mix(1.,smoothstep(-.06,.04,dot(vertical,source)),planet_sun.w);
		sky+=vec3(4.,3.1,2.1)*pow(max(0.,dot(reflected,source)),280.)*(1.-climate.x)*sunlight;
		sky=mix(sky,sky*vec3(.06,.10,.23),night);
		lit=mix(lit,sky,fresnel*(1.-night*.45));
		lit+=vec3(.54,.75,.89)*(.7*max(0.,water.y)+.14*smoothstep(.479-aa,.49+aa,r));
		lit*=.77+.23*(1.-smoothstep(.395,.50,r));
		// Distant openings keep a readable warm glow as details become subpixel.
		lit=mix(lit,vec3(1.78,.849,.214),night*smoothstep(2.25,5.6,lod)*.83);
		if(lantern)lit=vec3(2.85,1.39,.29)*night;
	}
	vec3 warm=mix(vec3(.89,.29,.046),lit,inside);
	ALBEDO=OUTPUT_IS_SRGB?pow(warm/(vec3(1.)+.68*warm),vec3(.51)):warm;
	ALPHA=(lantern?night:1.)*inside+.155*night*soft*(1.-inside);
}
