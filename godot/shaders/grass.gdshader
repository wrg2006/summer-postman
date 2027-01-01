shader_type spatial;
#include "res://shaders/window_light.gdshaderinc"
#include "res://shaders/cloud_shade.gdshaderinc"
#include "res://shaders/cut_map.gdshaderinc"
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D strata : repeat_enable, filter_linear_mipmap;
uniform vec4 climate;
uniform vec3 mower;
uniform vec3 air;
uniform float seconds;
uniform float radius;
uniform float reach;
uniform float inner;
uniform bool flowers;
uniform vec4 hoof0;
uniform vec4 hoof1;
uniform vec4 hoof2;
uniform vec4 hoof3;
uniform vec4 hoof4;
uniform vec4 hoof5;
varying vec3 base_color;
varying float lift;
varying float night;
varying vec3 spill;
float flatten(vec3 p,vec4 hoof){
	return max(0.,1.-length(p-hoof.xyz)*hoof.w);
}
void vertex(){
	// Each instance covers a nearly equal-area longitude sector. Randomize the
	// blade roots periodically within the sector, keeping the field world-locked.
	// Integer indices survive the compatibility renderer's half-precision storage.
	vec2 cell=1./INSTANCE_CUSTOM.zw;
	vec2 jitter=fract(INSTANCE_CUSTOM.xy*cell*vec2(257.639,453.38));
	vec2 coord=(INSTANCE_CUSTOM.xy+fract(UV2+jitter))*cell;
	float a=(coord.x-.5)*TAU;
	float b=(coord.y-.5)*PI;
	vec3 up=vec3(sin(b),cos(b)*cos(a),-cos(b)*sin(a));
	vec3 root=up*radius;
	night=local_night(up,climate.y);
	float away=distance(root,CAMERA_POSITION_WORLD);
	// Collapse invisible tufts before texture reads, wind and animal interaction.
	if(away>=reach || away<inner){
		VERTEX=root;
		NORMAL=up;
		base_color=vec3(0.);
		lift=0.;
		spill=vec3(0.);
	}else{
		vec3 f=vec3(0.,-sin(a),-cos(a));
		vec3 r=cross(f,up);
		vec2 q=root.xz+vec2(.63,-.53)*root.y;
		float patch=textureLod(strata,q*.033,1.).r;
		float fade=1.-smoothstep(reach*.78,reach,away);
		if(inner>0.) fade*=smoothstep(inner,inner*1.32,away);
		float size=mix(.68,1.29,patch);
		float short_grass=smoothstep(.116,.72,cut_at(coord));
		float car=clamp((length(root-mower)-.68)*2.4,0.,1.);
		float hoof=max(max(flatten(root,hoof0),flatten(root,hoof1)),max(flatten(root,hoof2),flatten(root,hoof3)));
		hoof=max(hoof,max(flatten(root,hoof4),flatten(root,hoof5)));
		float low=clamp(max(short_grass,hoof*1.24),0.,1.);
		float height=size*fade*(1.-low*.95)*mix(.12,1.,car);
		if(flowers)height*=1.-smoothstep(0.,.255,low);
		float u=UV.y;
		float flow=sin(dot(root,air)*.88-seconds*2.8+cos(q.x*.57+q.y*.62));
		float wave=.43+.32*flow+.25*sin(3.72*q.x+q.y*1.64+seconds*4.15+UV.x*.65);
		vec3 bend=air*wave*u*u*height*.126+(root-mower)*(1.-car)*.089*u*fade;
		vec3 local=VERTEX;
		// Broaden the middle layer as the close-up blades taper out.
		float width=1.+.37*smoothstep(9.,19.,away);
		float scale=flowers?height:max(.001,fade*(1.-short_grass*.76)*width);
		VERTEX=root+up*(local.y*height-.016)+(r*local.x-f*local.z)*scale+bend;
		vec3 dir=normalize(up+NORMAL.x*r*.49-NORMAL.z*f*.49+bend*.98);
		NORMAL=dir;
		if(flowers){
			base_color=COLOR.rgb*(.86+u*.19);
		}else{
			float value=clamp(.18+COLOR.r*.43+patch*.52+.18*flow,.0,1.);
			vec3 base=mix(vec3(.028,.084,.006),vec3(.122,.277,.025),value);
			vec3 tip=mix(vec3(.114,.274,.025),vec3(.477,.654,.088),value);
			base_color=mix(base*.57,tip,pow(max(u,0.),.8))*(.74+.44*COLOR.g);
			base_color=mix(base_color,vec3(.5,.63,.113),short_grass*.64);
		}
		base_color*=cloud_shade(root,seconds,climate,night)*local_fill(night,climate.y);
		lift=u;
		spill=window_spill(VERTEX);
	}
}
void fragment(){
	if (!FRONT_FACING) NORMAL=-NORMAL;
	float wet=climate.x;
	// UV.x is the per-blade seed. Only the exposed ends catch fine glints.
	float tip=wet*smoothstep(.50,.96,lift)*(.26+.74*UV.x);
	vec3 damp=flowers?vec3(.88,.91,.92):vec3(.61,.737,.86);
	ALBEDO=(OUTPUT_IS_SRGB?pow(max(vec3(0.),base_color),vec3(.52)):base_color)*mix(vec3(1.),damp,wet);
	ROUGHNESS=.915-wet*.24-tip*.33;
	SPECULAR=.16+.094*wet+.16*tip;
	AO=.65+.35*lift;
	EMISSION=base_color*(.084+.111*lift)*(1.-night*.82)*(1.-.32*wet);
	float grazing=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	EMISSION+=vec3(.049,.079,.103)*tip*tip*grazing*grazing*(1.-.84*night);
	EMISSION+=spill*(OUTPUT_IS_SRGB?1.16:.60)*(.16+base_color*1.58)*(.53+.47*lift);
	BACKLIGHT=base_color*.16;
}
