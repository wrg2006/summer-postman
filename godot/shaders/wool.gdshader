shader_type spatial;
#include "res://shaders/window_light.gdshaderinc"
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stockinette : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crochet : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D spun : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 sun = vec4(0.55,0.8,-0.24,1.0);
uniform vec4 climate = vec4(0.0);

void fragment(){
	float tag = floor(UV2.x+0.5);
	vec3 dye = COLOR.rgb;
	float view = clamp(dot(NORMAL,VIEW),0.,1.);
	vec3 l = (VIEW_MATRIX*vec4(sun.xyz,0.)).xyz;
	float light = clamp(dot(l,NORMAL)*0.53+0.6,0.,1.);
	float halo = pow(1.0-view,2.65);
	bool metal = tag==3.;
	bool enamel = tag==4.;
	bool sparkle = tag==7.;
	vec3 wool = vec3(0.);
	if(tag==10.){
		ALBEDO=dye*.74;
		EMISSION=mix(sqrt(dye),vec3(1.,.69,.39),.31)*(.14+.5*light+.38*halo)*(.1+.9*sun.w);
		ROUGHNESS=.9;
	}else if(metal || enamel || sparkle){
		ALBEDO = dye;
		METALLIC = metal ? 0.67 : 0.015;
		ROUGHNESS = metal ? .28 : .168;
		SPECULAR = .55;
		EMISSION = dye*(sparkle ? .96 : metal ? .18 : .025)*(.34+.66*sun.w);
	}else{
		vec2 pos = UV*.25;
		vec4 ring = texture(crochet,pos);
		vec4 vee = texture(stockinette,pos);
		vec4 strand = texture(spun,pos*.79);
		bool plied = tag==2. || tag==6.;
		vec4 stitch = plied ? strand : (tag==1. || tag==8.) ? ring : vee;
		if(tag==5.){
			vec2 axis = abs(fract(UV/3.0+.5)-.5);
			vec2 aa = fwidth(UV/3.)*.65;
			vec2 check = 1.-smoothstep(vec2(.062)-aa,vec2(.091)+aa,axis);
			float stripe = max(check.x,check.y);
			dye = mix(dye,vec3(.54,.84,.56),stripe*.89);
			stitch.b += stripe*.055;
		}
		float groove = smoothstep(.36,1.0,stitch.b);
		float relief = tag==8. ? .86 : (tag==6. ? .36 : .989);
		vec3 thread = vec3(stitch.rg,sqrt(max(0.,1.-dot(stitch.rg*2.-1.,stitch.rg*2.-1.)))*.5+.5);
		NORMAL_MAP=thread;
		NORMAL_MAP_DEPTH=relief;
		float shading = mix(.16,1.21,groove)*(.8+.34*stitch.a);
		float wet = climate.x;
		wool=dye*mix(1.,shading,tag==8.?.72:.92)*(1.-.16*wet);
		wool*=1.0-.13*abs(stitch.g-.5);
		ALBEDO=wool;
		AO=.65+.35*groove;
		ROUGHNESS=mix(.965,.76,stitch.a)-wet*.14;
		SPECULAR=.22;
		RIM=.105;
		RIM_TINT=.73;
		vec3 fluff = mix(sqrt(dye),vec3(1.,.89,.66),.34);
		float grazing = pow(clamp(1.-dot(VIEW,l)*.5-.5,0.,1.),2.);
		EMISSION = (wool*.086+fluff*halo*mix(.16,.77,grazing)*(.21+light*.79)*(.74+stitch.a*.57))*(.19+.81*sun.w);
	}
	if(OUTPUT_IS_SRGB){
		ALBEDO=pow(max(ALBEDO,vec3(.001)),vec3(.51))*.877;
		EMISSION=EMISSION*.6+ALBEDO*(.061+.042*climate.y);
	}
	EMISSION+=window_spill((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz)*(.065+ALBEDO*.89)*(OUTPUT_IS_SRGB?.59:.93);
}
