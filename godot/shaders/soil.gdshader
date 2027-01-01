shader_type spatial;
#include "res://shaders/window_light.gdshaderinc"
#include "res://shaders/cloud_shade.gdshaderinc"
#include "res://shaders/cut_map.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D clippings : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D strata : repeat_enable, filter_linear_mipmap;
uniform vec4 climate;
uniform vec3 mower;
uniform float seconds;
varying vec3 point;
void vertex(){point=VERTEX;}
float hash(vec2 v){
	vec3 h=fract(v.xyx*vec3(.1031,.103,.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float rings(vec2 p){
	vec2 id=floor(p);
	float tick=seconds*2.35+hash(id);
	float phase=fract(tick);
	vec2 site=id+mod(floor(tick),127.)*vec2(.462,1.272);
	float d=length(fract(p)-.27-.46*vec2(hash(site+3.1),hash(site-.74)));
	float r=phase*.29-d;
	float attack=smoothstep(0.,.08,phase)*(1.-smoothstep(.27,.99,phase));
	return attack*exp(-r*r*827.)*sin(99.*r);
}
void fragment(){
	vec3 q=normalize(point);
	vec2 uv=vec2(atan(-q.z,q.y)/TAU,asin(clamp(q.x,-1.,1.))/PI)+.5;
	float mown=smoothstep(.14,.88,cut_at(uv));
	vec3 w=pow(abs(q),vec3(6.));
	w/=dot(w,vec3(1.));
	vec3 uvw=point*.57;
	float grain=dot(w,vec3(texture(clippings,uvw.yz).r,texture(clippings,uvw.xz).r,texture(clippings,uvw.xy).r));
	vec2 p=point.xz+point.y*vec2(.63,-.53);
	vec3 patches=texture(strata,p*.033).rgb;
	vec3 layers=texture(strata,point.yz*.024).rgb*w.x+texture(strata,point.xz*.024).rgb*w.y+texture(strata,point.xy*.024).rgb*w.z;
	float away=distance(CAMERA_POSITION_WORLD,point);
	float distant=smoothstep(17.,55.,away);
	float terrain=.48+.239*sin(p.x*.56+sin(p.y*.766))+(patches.r-.5)*1.27+.22*(patches.g-.5);
	float globe=.65+(layers.r-.5)*1.77+(layers.g-.5)*.46+.149*sin(point.y*.414+point.x*.288+sin(point.z*.622));
	float field=clamp(mix(terrain,globe,distant),.05,.98);
	vec3 lawn=mix(vec3(.071,.172,.014),vec3(.245,.409,.056),field);
	vec3 lane=mix(vec3(.302,.429,.057),vec3(.56,.661,.157),field);
	float contact=smoothstep(.52,1.36,distance(point,mower));
	vec3 base=mix(lawn*.68,lane*.77,mown)*(.328+1.2*grain+patches.b*.092)*(.33+.67*contact);
	float wet=climate.x;
	float pool=0.;
	float damp=0.;
	float ripple=0.;
	if(wet>.001 && away<31.){
		// Water gathers in the same shallow hollows across the entire sphere.
		// A fixed mip keeps the water line still as the camera approaches.
		vec3 basin=point*.214+vec3(.02,.31,.57);
		vec2 soil=textureLod(strata,basin.yz,2.4).rg*w.x+
			textureLod(strata,basin.xz,2.4).rg*w.y+
			textureLod(strata,basin.xy,2.4).rg*w.z;
		float level=.77*soil.r+.23*soil.g+.069*(grain-.5);
		float bank=.60-.11*wet;
		damp=wet*smoothstep(bank-.124,bank+.025,level)*(1.-smoothstep(15.,31.,away));
		pool=smoothstep(bank-.025,bank+.047,level)*smoothstep(.09,.9,wet);
		pool*=(.34+.66*mown)*(1.-smoothstep(15.,31.,away));
		if(away<17.){
			if(w.x>.002)ripple+=w.x*rings(point.yz*1.55);
			if(w.y>.002)ripple+=w.y*rings(point.xz*1.55);
			if(w.z>.002)ripple+=w.z*rings(point.xy*1.55);
			ripple*=1.-smoothstep(8.,17.,away);
		}
	}
	vec3 vdx=dFdx(VERTEX);
	vec3 vdy=dFdy(VERTEX);
	float height=grain*.006*(1.-.94*pool)+ripple*(.0008*wet+.0027*pool);
	vec3 dx=cross(vdy,NORMAL);
	vec3 dy=cross(NORMAL,vdx);
	float det=dot(vdx,dx);
	NORMAL=normalize(NORMAL-sign(det)*(dFdx(height)*dx+dFdy(height)*dy)/max(1e-7,abs(det)));
	float night=local_night(q,climate.y);
	vec3 albedo=base*cloud_shade(point,seconds,climate,night)*(1.-wet*.296)*(1.-damp*.23-pool*.40);
	albedo+=vec3(.095,.084,.012)*distant*smoothstep(.694,.998,field)*(1.-wet);
	albedo*=local_fill(night,climate.y);
	ALBEDO=OUTPUT_IS_SRGB?pow(max(albedo,vec3(0.)),vec3(.555)):albedo;
	if(OUTPUT_IS_SRGB)ALBEDO*=mix(vec3(1.),vec3(.91,.83,.97),mown);
	ROUGHNESS=mix(.97-.31*wet-.137*damp,.125+.078*abs(ripple),pool);
	SPECULAR=.28+wet*.11+pool*.095;
	METALLIC=0.;
	AO=.5+.5*contact;
	vec3 spill=window_spill(point);
	EMISSION=albedo*.045*(1.-night)+spill*(.16+albedo*1.17)*(OUTPUT_IS_SRGB?.63:1.);
	if(pool>.001){
		// Supplement the engine sky probe with a soft overcast horizon
		// and warm light from the same apertures that illuminate the lawn.
		float angle=1.-clamp(dot(NORMAL,VIEW),0.,1.);
		float sheen=.11+.59*angle*angle+.22*max(ripple,0.);
		vec3 reflected=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		vec2 direction=reflected.xz+reflected.y*vec2(.397,.74);
		float overcast=textureLod(strata,direction*.31+vec2(.0014,-.0038)*seconds,3.).r;
		vec3 sky=mix(vec3(.36,.55,.72),vec3(.038,.074,.144),night);
		vec3 reflection=sky*sheen*(.56+overcast)+spill*(.22+.42*angle);
		EMISSION+=reflection*pool*contact*(OUTPUT_IS_SRGB?1.89:.97);
	}
}
