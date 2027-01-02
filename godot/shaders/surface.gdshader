shader_type spatial;
#include "res://shaders/window_light.gdshaderinc"
#include "res://shaders/cloud_shade.gdshaderinc"
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable, hint_normal;
uniform sampler2D rough : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D patina : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D beads : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 sun = vec4(0.55,0.8,-0.24,1.);
uniform vec4 climate = vec4(0.);
uniform vec3 air = vec3(1.,0.,0.);
uniform int kind;
uniform bool facade=false;
uniform float repeat_x = 1.0;
uniform float seconds;
uniform vec4 cloth = vec4(0.);
varying vec3 p;
varying vec3 n;
varying float cloud;
varying float night;

void vertex(){
	p=VERTEX;
	vec3 anchor=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	night=kind<4?climate.y:local_night(anchor,climate.y);
	cloud=kind==9?1.:cloud_shade(anchor,seconds,climate,night);
	n=NORMAL;
	if(kind==5){
		vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
		float wave=sin(dot(wp,vec3(1.45,1.1,.96))+seconds*2.)*.044+.019*sin(wp.x*5.+seconds*4.);
		VERTEX+=transpose(mat3(MODEL_MATRIX))*air*wave;
	}
	if(kind==7){
		float v=UV.y;
		float dx=VERTEX.x-cloth.x;
		float sheet=1.0-smoothstep(.18,1.92,abs(dx));
		float push=cloth.y*sheet;
		VERTEX.z+=v*(.12*sin(seconds*2.1+VERTEX.x*2.-v*2.)+.056*sin(seconds*3.37+VERTEX.x*7.5)+push);
		VERTEX.x+=v*(.11*sin(seconds*.94)+.26*dx*abs(push));
		VERTEX.y+=v*abs(push)*(.85+.11*cos(6.*dx))+.16*v*cloth.z*sheet;
		NORMAL=normalize(NORMAL+vec3(.3*v*cos(7.5*VERTEX.x+seconds*3.37),.52*push,0.));
	}
}

void fragment(){
	float rainy=climate.x;
	float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.4);
	float side=clamp(.51+.49*dot((VIEW_MATRIX*vec4(sun.xyz,0.)).xyz,NORMAL),0.,1.);
	float brightness=1.-.92*night;
	vec2 xy = kind==2?UV2:UV*vec2(repeat_x,1.0);
	vec4 tex=texture(paint,xy);
	if((kind==2 && tex.a<.36)||(kind==5 && tex.a<.41))discard;
	vec3 base=tex.rgb*COLOR.rgb;
	if(OUTPUT_IS_SRGB) base=pow(max(COLOR.rgb,vec3(.0001)),vec3(.54))*tex.rgb;
	float metal=0.;
	float spec=.33;
	float r=.89;
	float fuzz=0.;
	vec3 halo=vec3(0.);
	if(kind<=2){
		float id=kind==0 ? floor(UV2.x+.5) : 2.0;
		bool steel=id==1.;
		bool tyre=id==5.||id==3.;
		bool coated=id==0.||id==4.;
		vec3 norm=texture(grain,UV).rgb;
		r=texture(rough,UV).r;
		vec2 plane=abs(n.y)>.56?p.xz:(abs(n.z)>.67?p.xy:p.zy);
		vec4 wear=texture(patina,plane*1.63);
		vec4 detail=texture(patina,plane*5.7);
		float stain=wear.x*.66+detail.b*.34;
		float edge = kind==0 ? clamp(UV2.y,0.,1.) : 0.;
		if(coated){
			// Small exposed metal flecks follow the convex edges of the stamped shell.
			vec4 nicks=texture(patina,plane*3.87+vec2(.174,.085));
			float chips=detail.b*.31+wear.x*.32+nicks.r*.22+edge*.255;
			float chip=smoothstep(.696,.794,chips);
			float scratch=wear.a*.66+detail.a*.39;
			vec3 raw_steel=mix(vec3(.092,.053,.033),vec3(.474,.447,.367),smoothstep(.73,.798,chips));
			base=mix(base*(.61+.78*stain),raw_steel,clamp(chip*.88+scratch*.87,0.,1.));
			base+=.016*edge;
			norm.xy+=vec2(dFdx(chip),-dFdy(chip))*.17;
			r=clamp(.315+.296*stain+.083*chip+.36*scratch+.11*(r-.49),.2,.86);
			metal=.156+.575*chip;
			CLEARCOAT=.295;
			CLEARCOAT_ROUGHNESS=.46;
		}else if(steel){
			metal=.71;
			base*=.68+.55*wear.g+.13*stain;
			r=mix(.27,.52,detail.g);
		}else if(tyre){
			r=.825+.11*stain;
			base=mix(base,vec3(.127,.069,.026),smoothstep(.38,.82,stain)*.38);
		}else{
			base*=.64+.7*stain;
			r=clamp(r*.91,.28,.94);
		}
		if(kind==2){
			if(UV2.y>.65 && UV2.x<.705)halo+=base*(.12+night*.96);
			if(UV2.y>.87 && UV2.x>.705)halo+=base*vec3(4.,2.,.85)*night;
		}
		if(kind==0 && p.z<-1.212){
			vec2 to_lens=vec2(abs(p.x)-.245,p.y-.837);
			float lens=1.-smoothstep(.052,.064,length(to_lens));
			float power=clamp(night+.36*climate.z+.47*rainy,0.,1.);
			halo+=vec3(1.,.58,.19)*(.31+2.5*power)*lens;
			halo+=vec3(1.,.91,.545)*power*exp(-dot(to_lens,to_lens)*1010.);
		}
		spec=.49;
		if(rainy>.001){
			// Keep the bead pattern attached to the painted panel. Its alpha
			// channel stores an individual lifetime offset for every drop.
			vec4 drop=texture(beads,plane*(kind==2?2.02:1.68));
			float age=fract(seconds*.197+drop.a);
			float exposed=clamp(n.y+.44,0.,1.);
			float wet=rainy*exposed;
			float bead=wet*drop.b*smoothstep(0.,.14,age)*(1.-smoothstep(.77,1.,age));
			if(tyre || kind==1)bead*=.19;
			if(kind==2)bead*=.61;
			norm.xy=mix(norm.xy,drop.xy,bead*.92);
			vec2 slope=drop.xy*2.-1.;
			float cap=1.-smoothstep(.08,.53,length(slope+vec2(.36,.36)));
			float arc=smoothstep(.28,.8,slope.y-.36*slope.x);
			vec3 light=vec3(.64,.83,1.)*(.14+.86*brightness);
			halo+=light*bead*(.075+.74*cap+.29*arc);
			if(coated){
				CLEARCOAT+=.29*wet;
				CLEARCOAT_ROUGHNESS-=.19*wet;
				halo+=light*wet*(.026+.135*fresnel);
			}
			r=max(tyre?.47:.155,r-wet*(tyre?.31:.212)-.055*bead);
			base*=1.-rainy*(tyre?.22:.108)-bead*(.29+.2*slope.y);
		}
		NORMAL_MAP=norm;
		NORMAL_MAP_DEPTH=steel?.51:(coated?.69:.94);
		r=max(.142,r);
		halo+=vec3(.93,.92,1.)*(.035+metal*.065)*fresnel*side*brightness;
	}else if(kind==3){
		base=vec3(.86,.98,.14);
		halo=base*.56;
	}else if(facade){
		// UV2.x labels the building finish. UV2.y carries soft occlusion.
		float finish=round(UV2.x);
		vec2 plane=abs(n.y)>.64?p.xz:(abs(n.z)>.64?p.xy:p.zy);
		bool profile=finish==1. && UV.x<.025;
		vec2 coord=profile ? plane*vec2(.54,.92)+vec2(floor((p.y-.508)/.188)*.243,0.) : UV*2.3;
		if(finish!=1.)coord=plane*(finish==3.?2.9:.82);
		if(finish==13.)coord=plane.yx*.83;
		if(finish==11.)coord=plane*4.;
		vec3 detail=texture(patina,coord).rgb-.5;
		float grain_value=finish==1.||finish==13.?detail.r:detail.g;
		float strength=OUTPUT_IS_SRGB?.54:1.;
		if(finish==1. || finish==2. || finish==3. || finish==13.){
			float weight=finish==1.?.62:(finish==2.?.71:.48);
			if(finish==1. && !profile){
				// Retain a hint of the old painted knots on frames and shutters.
				vec3 tint=OUTPUT_IS_SRGB?pow(max(COLOR.rgb,vec3(.0001)),vec3(.54)):COLOR.rgb;
				base=mix(base,tint*(OUTPUT_IS_SRGB?.89:.8),.82);
			}
			base*=1.+grain_value*weight*strength;
			if(finish==2. && p.y<.41){
				// A lime wash softens the old dark stone mottling on the plinth.
				vec3 wash=OUTPUT_IS_SRGB?pow(max(COLOR.rgb,vec3(.0001)),vec3(.54)):COLOR.rgb;
				base=mix(base,wash*(.84+grain_value*.44),.53);
			}
			r=clamp((finish==1.?.66:.84)-grain_value*.29,.44,.97);
			spec=finish==1.?.35:.23;
		}else if(finish==4. || finish==5.){
			bool leaf=finish==4.;
			r=leaf?.61:.77;
			spec=leaf?.36:.25;
			fuzz=leaf?.09:.19;
			halo=base*(leaf?.085:.13)*brightness;
		}else if(finish==6.){
			metal=.54;
			r=.46;
		}else if((finish>=7. && finish<=10.) || finish==14.){
			// Packed material data: fired clay, brick, painted pine, oak.
			vec2 sample_at=plane;
			if(finish==7.)sample_at=abs(n.y)>.45?p.xz*vec2(1.6,1.3):plane*1.6;
			if(finish==8.)sample_at=plane*2.3;
			if(finish==9.)sample_at=plane*1.05;
			if(finish==10.)sample_at=plane*vec2(.86,1.16);
			if(finish==14.)sample_at=plane.yx*1.2;
			vec4 grain_set=texture(beads,sample_at)-.5;
			float field=finish==7.?grain_set.r:(finish==8.?grain_set.g:(finish==9.?grain_set.b:grain_set.a));
			float grain_amount=finish==8.?1.23:(finish==9.?.68:.85);
			base*=1.+strength*grain_amount*field;
			r=(finish==8.?.91:(finish==9.?.55:.74))-.27*field;
			spec=finish==9.?.41:.28;
		}else if(finish==11.){
			metal=.64;
			r=.38-.34*detail.b;
			spec=.58;
			base*=1.+detail.b*.57*strength;
			halo=base*(.09+.12*fresnel)*brightness;
		}else if(finish==12.){
			r=.39;
			float lamp_core=1.-smoothstep(.012,.099,abs(p.y-2.259));
			halo=vec3(1.,.55,.177)*(.13+night*(1.5+1.35*lamp_core));
		}else if(finish>=15.){
			vec3 grain_set=texture(rough,plane*(finish==15.?1.42:(finish==16.?1.05:(finish==18.?.53:3.6)))).rgb-.5;
			float field=finish==15.?grain_set.r:(finish==16.?grain_set.g:grain_set.b);
			if(finish==18.)field=.54*grain_set.g+.53*detail.g;
			base*=1.+field*strength*(finish==16.?1.25:.9);
			r=.89-.18*field;
			fuzz=finish==16.?0.:.29;
			spec=.22;
		}
		float contour=mix(1.,UV2.y,strength);
		base*=contour;
		halo*=contour;
	}else if(kind==5){
		base*=OUTPUT_IS_SRGB?vec3(.901,.946,.88):vec3(1.04,1.05,.93);
		halo=base*.185*brightness;
		fuzz=.25;
	}else if(kind==6 || kind==7){
		fuzz=.52;
		r=.96;
		spec=.24;
		halo+=base*.065*brightness;
		if(kind==6){
			// Each four-unit UV strip identifies a material in the bind pose.
			float part=floor(UV2.x*.25);
			if(part>=1. && part<=4.){
				vec2 st=vec2(UV2.x-part*4.,UV2.y);
				vec4 fields=texture(rough,st*(part==1.?1.24:(part==2.?1.85:3.25)))-.5;
				float fiber=part==1.?fields.r:(part==2.?fields.g:(part==3.?fields.b:fields.a));
				base*=1.+fiber*(OUTPUT_IS_SRGB?.45:.85);
				fuzz=part==4.?0.:(part==1.?.38:.68);
				r=(part==4.?.49:.91)-.26*fiber;
				spec=part==4.?.42:.22;
				halo+=base*fuzz*fresnel*.17*brightness;
			}else if(part>=5.){
				fuzz=0.;
				r=part==5.?.32:(part==6.?.46:.32);
				spec=part==5.?.29:(part==6.?.38:.57);
				metal=part==7.?.59:0.;
			}
		}
	}else if(kind==8){
		NORMAL_MAP=texture(grain,xy).rgb;
		NORMAL_MAP_DEPTH=.81;
		r=texture(rough,xy).r;
		fuzz=.34;
	}else if(kind==9){
		halo+=base*.83+vec3(.045,.021,.005);
		base*=.62;
	}else{
		base*=.98;
	}
	vec3 world=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	if(kind>3 && kind!=9 && rainy>.001){
		float up=dot(mat3(INV_VIEW_MATRIX)*NORMAL,normalize(world));
		float wet=rainy*smoothstep(-.27,.77,up);
		if(kind==4){
			// Warm wooden rails soak up more water than the pale plaster.
			// Gloss stays concentrated on upward-facing rails and roof tiles.
			float timber=smoothstep(.038,.23,base.r-base.b);
			base*=1.-rainy*(.113+.13*timber)-.08*wet;
			r-=rainy*.105+wet*(.28+.13*timber);
			spec+=wet*.084;
			halo+=vec3(.043,.066,.089)*wet*fresnel*brightness;
		}else if(kind==5){
			base*=1.-rainy*.19;
			r-=rainy*.16+wet*.31;
			spec+=wet*.061;
		}else{
			// Absorbent fibres darken without acquiring a polished coat.
			base*=1.-rainy*.18;
			r-=rainy*.119;
		}
	}
	ALBEDO=base*cloud;
	if(kind>3 && kind!=9) ALBEDO*=local_fill(night,climate.y);
	if(OUTPUT_IS_SRGB && (kind==6 || kind==7)){
		// Keep detail in wool and white linen under LDR directional lighting.
		ALBEDO*=1.-.21*smoothstep(.48,.98,max(base.r,max(base.g,base.b)));
		fuzz*=.65;
	}
	ROUGHNESS=clamp(r,.09,1.);
	METALLIC=metal;
	SPECULAR=spec;
	RIM=fuzz;
	RIM_TINT=.55;
	EMISSION=halo+fresnel*(.015+fuzz*.26)*mix(base,vec3(.95,.86,.53),.42)*(.22+.78*side)*brightness;
	EMISSION+=window_spill(world)*(.065+ALBEDO*.89)*(OUTPUT_IS_SRGB?.59:.93);
}
