shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/cloud_medium.gdshaderinc"
uniform vec3 eye;
uniform mat3 axes;
uniform vec2 lens;
uniform vec3 moon;
uniform float night;
uniform float dawn;
uniform bool planetary;
uniform int samples;
uniform vec4 flash;
uniform sampler2D shadow_tex : filter_linear, repeat_disable;

// Higher clouds stay lit after the meadow enters shadow. On the small
// planet, the solid sphere can eclipse the sun even within one cloud.
vec3 illuminate(vec3 p,vec3 ray,vec3 weather,float pigment,float density){
	vec3 up=normalize(p);
	float h=length(p)-radius;
	vec3 sun=sun_frame[2];
	float elevation=dot(planetary?up:home,sun);
	float above=elevation+sqrt(max(0.,1.-pow(radius/(radius+h),2.)));
	float sunshine=smoothstep(-.04,.10,above);
	float blue_hour=overview?1.-smoothstep(-.54,.014,elevation):night;
	float darkness=blue_hour*(1.-.35*sunshine*smoothstep(.03,.76,above));
	vec3 light_dir=normalize(mix(sun,moon,smoothstep(.25,.9,blue_hour)));
	// Integrate extinction along the light path at increasing intervals.
	float near_mass=sample_field(p+light_dir*3.2,weather,false).x;
	float block=near_mass*6.;
	block+=sample_field(p+light_dir*13.,weather,false).x*12.;
	block+=sample_field(p+light_dir*33.,weather,false).x*21.;
	if(samples>42)block+=sample_field(p+light_dir*64.,weather,false).x*26.;
	float direct=exp(-block*.117);
	float bounced=exp(-block*.022);
	float crown=smoothstep(37.,122.,h);
	float view_sun=max(0.,dot(ray,sun));
	float rim=pow(view_sun,9.)*.35+pow(view_sun,80.)*.95;
	float twilight=1.-smoothstep(.04,.57,abs(dot(home,sun)));
	if(overview)twilight=1.-smoothstep(.02,.42,abs(elevation));
	float relief=clamp(.5+.9*(density-near_mass),0.,1.);
	float depth=clamp(.32*direct+.28*bounced+.145*crown+.24*relief+.64*(pigment-.5),0.,1.);
	vec3 shade=mix(vec3(.087,.149,.298),vec3(.34,.482,.68),.20+.55*crown);
	vec3 pearl=vec3(1.04,.972,.832);
	vec3 ink=mix(shade,pearl,smoothstep(.19,.93,depth));
	ink+=vec3(.064,.057,.034)*direct+vec3(.025,.051,.092)*bounced;
	vec3 plum=mix(vec3(.218,.104,.154),vec3(.172,.133,.257),dawn);
	vec3 peach=mix(vec3(1.19,.50,.104),vec3(1.13,.57,.446),dawn);
	vec3 amber=mix(plum,peach,smoothstep(.1,.94,depth));
	amber+=vec3(.24,.14,.068)*direct;
	ink=mix(ink,amber,twilight);
	ink+=vec3(1.,.79,.52)*rim*(.06+.82*direct)*(1.-.44*density);
	vec3 indigo=mix(vec3(.009,.016,.044),vec3(.118,.172,.315),depth*depth);
	indigo+=vec3(.24,.425,.72)*pow(max(0.,dot(ray,moon)),13.)*direct;
	vec3 c=mix(ink,indigo,darkness);
	c=mix(c,indigo,blue_hour*(1.-smoothstep(-.52,.0,dot(home,sun)))*(overview?0.:1.));
	float rain=weather.r;
	vec3 storm=mix(vec3(.038,.061,.105),vec3(.50,.577,.70),depth);
	c=mix(c,mix(storm,indigo*.56,blue_hour),rain*.9);
	c=mix(c,mix(vec3(.67,.72,.77),vec3(.06,.092,.19),blue_hour),weather.g*.42);
	float sheet=exp(-11.*(1.-dot(ray,flash.xyz)));
	c+=vec3(.61,.73,1.)*sheet*flash.w*(.61+1.18*bounced)*(.25+.75*rain);
	return c*(.79+.375*pigment);
}

vec4 trace_clouds(vec3 ray,float offset){
	vec2 solid=crossing(eye,ray,radius);
	if(!overview && solid.x>0. && solid.y>solid.x+.02)return vec4(0.);
	float stretch=overview?3.6:1.;
	vec2 shell=crossing(eye,ray,radius+TOP/stretch);
	float begin=max(0.,shell.x);
	float end=shell.y;
	if(!overview)begin=crossing(eye,ray,radius+BASE).y;
	else if(solid.x>0. && solid.y>solid.x+.02)end=solid.x;
	if(end<=begin)return vec4(0.);
	float stride=(end-begin)/float(samples);
	vec3 color=vec3(0.);
	float trans=1.;
	vec3 weather=forecast.xyz;
	for(int i=0;i<72;i++){
		if(i>=samples || trans<.007)break;
		float t=begin+(float(i)+offset)*stride;
		vec3 pos=eye+ray*t;
		vec3 up=normalize(pos);
		if(overview)pos+=up*((length(pos)-radius)*(stretch-1.));
		if(i%4==0 || overview)weather=air_mass(up);
		vec2 field=sample_field(pos,weather,true);
		if(field.x<.004)continue;
		float opacity=1.-exp(-field.x*stride*stretch*.145);
		vec3 lit=illuminate(pos,ray,weather,field.y,field.x);
		// Aerial perspective softens the far edges, not the extinction
		// that masks the stars and the moon behind a solid cloud core.
		float haze=smoothstep(110.,380.,t)*.33;
		vec3 air=mix(vec3(.405,.604,.87),vec3(.05,.087,.188),night);
		if(!overview)lit=mix(lit,air,haze*(1.-.6*forecast.x));
		color+=trans*opacity*lit;
		trans*=1.-opacity;
	}
	float alpha=1.-trans;
	if(overview){
		// Keep the route legible and allow the lit night side to show through.
		float edge=1.-smoothstep(.89,1.18,length(cross(eye,ray))/radius);
		float weight=(.31+.23*edge)*(.55+.45*edge);
		return vec4(color,alpha)*weight;
	}
	// Integrate sunbeams through gaps in the projected volume.
	float phase=pow(max(0.,dot(ray,sun_frame[2])),5.);
	if(samples>32 && phase>.045 && night<.97 && forecast.x<.96){
		float beam=0.;
		for(int j=0;j<9;j++){
			vec3 p=eye+ray*(float(j)+offset)*min(9.,begin/9.);
			vec2 uv=(transpose(sun_frame)*p).xy*(.5/extent)+.5;
			beam+=textureLod(shadow_tex,uv,0.).r;
		}
		beam*=.016*phase*(1.-night)*(1.-forecast.x)*(1.-forecast.z);
		color+=vec3(1.,.81,.5)*beam;
		alpha+=beam*(1.-alpha);
	}
	return vec4(color,alpha);
}
void fragment(){
	vec2 xy=UV*2.-1.;
	vec3 ray=normalize(axes*vec3(lens.x*xy.x,-lens.y*xy.y,-1.));
	float noise=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	vec4 cloud=trace_clouds(ray,.5+.49*(noise-.5));
	// Linear premultiplied radiance is stored in the offscreen target.
	COLOR=cloud;
}
