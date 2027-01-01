shader_type sky;
uniform mat3 celestial = mat3(1.);
uniform vec3 moon_right = vec3(1.,0.,0.);
uniform float dawn;
uniform bool space_view;
uniform mat3 horizon = mat3(1.);
uniform vec3 solar = vec3(0.,1.,0.);
uniform vec3 lunar = vec3(0.,.6,-.8);
uniform vec4 climate = vec4(0.);
uniform sampler2D nebula : filter_linear_mipmap, repeat_enable;
uniform sampler2D luna : filter_linear_mipmap, repeat_enable;
uniform float seconds;
uniform float clear_day;

float hash(vec3 p) {
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
// Project seeded stars onto the celestial sphere once per occupied cell.
// Reject centers near cell boundaries so no point jumps as the camera turns.
vec3 stars(vec3 d,float scale,float chance,float size,float pixel,float halo){
	vec3 id=floor(d*scale);
	float power=hash(id+scale*.57);
	if(power>chance)return vec3(0.);
	vec3 pos=id+.12+.76*vec3(hash(id-14.7),hash(id+64.2),hash(id+6.1));
	vec3 star=normalize(pos);
	vec3 bounds=abs(star*scale-id-.5);
	float edge=.5-max(bounds.x,max(bounds.y,bounds.z));
	if(edge<.055)return vec3(0.);
	float mag=1.-power/chance;
	vec3 delta=d-star;
	float r2=dot(delta,delta);
	float radius=size*(.74+.45*mag);
	// Convolve a Gaussian star with a pixel footprint to retain subpixel flux.
	float variance=radius*radius+.235*pixel*pixel;
	float coverage=radius*radius/variance;
	float core=exp(-.5*r2/variance)*coverage;
	float glow=halo*exp(-r2/(variance*19.))*.064;
	float rays=0.;
	if(halo>1. && r2<.00027){
		vec3 tangent=normalize(cross(star,vec3(.21,.91,.34)));
		vec2 axis=abs(vec2(dot(delta,tangent),dot(delta,cross(star,tangent))));
		float a=min(axis.x,axis.y);
		// Diffraction grows briefly on bright peaks, without changing the
		// angular position or stretching ordinary points into crosses.
		float peak=pow(max(0.,sin(seconds*(1.12+.92*mag)+hash(id-5.)*TAU)),12.);
		rays=(.11+.45*peak)*exp(-a*a/(variance*.20)-sqrt(r2)*189.)*mag;
		glow+=.009*exp(-r2/(variance*133.));
	}
	// Three unsynchronised oscillators per star. Keep faint stars steady enough
	// for slow pans, with occasional brighter peaks among the guide stars.
	float seed=hash(id+9.);
	float phase=seed*TAU;
	float t=seconds*(.63+1.61*hash(id-31.));
	float wave=.49*sin(t*2.12+phase)+.34*sin(t*3.47+phase*7.)+.17*sin(t*5.36+phase*18.);
	float energy=1.+wave*min(.96,.44+.42*halo)+halo*1.47*smoothstep(.42,.94,wave);
	float heat=hash(id+17.);
	vec3 color=mix(vec3(.46,.68,1.),vec3(1.,.96,.85),smoothstep(.16,.8,heat));
	color=mix(color,vec3(1.,.55,.26),smoothstep(.86,1.,heat));
	float fade=smoothstep(0.,.09,edge-max(max(abs(delta.x),abs(delta.y)),abs(delta.z))*scale);
	return color*(core+glow*sqrt(coverage)+rays)*energy*(.27+.95*mag*mag)*fade;
}

vec3 star_cloud(vec3 d,float pixel,out float density){
	vec3 pole=normalize(vec3(.462,.752,.4));
	vec3 center=normalize(vec3(0.,pole.z,-pole.y));
	vec3 side=cross(center,pole);
	float lat=asin(clamp(dot(d,pole),-1.,1.));
	density=0.;
	if(abs(lat)>.589)return vec3(0.);
	float angle=atan(dot(d,side),dot(d,center));
	vec2 uv=vec2(.5+angle/TAU,.5+lat/(TAU*.1875));
	// Explicit LOD avoids a derivative seam at the longitude wrap.
	float lod=max(0.,log2(pixel*float(textureSize(nebula,0).x)/TAU));
	float f=textureLod(nebula,uv,lod).r;
	float base=textureLod(nebula,uv,lod+3.6).r;
	float lobe=.48+.32*cos(angle*5.+lat*12.)+.20*sin(angle*14.-lat*5.+base*4.);
	float wisps=clamp(f+(f-base)*.42,0.,1.);
	vec3 tint=mix(vec3(.075,.35,.88),vec3(.67,.185,.536),lobe);
	tint=mix(tint,vec3(1.03,.74,.49),smoothstep(.47,.91,wisps)*(.8+.20*cos(7.*angle)));
	density=wisps*wisps;
	return tint*density*.94+vec3(.084,.104,.32)*base*base;
}

// Local orthographic projection of the lunar globe. Occlude distant stars
// and trails even on the unlit limb, then add light scattered by the air.
vec3 moonlight(vec3 background,vec3 d,float m,float pixel){
	const float radius=.061;
	vec3 air=vec3(.37,.55,.94)*(.152*pow(m,19.)+.23*pow(m,177.));
	if(m<.98)return background+air;
	vec3 x=moon_right;
	vec3 y=cross(x,lunar);
	vec2 p=vec2(dot(d,x),dot(d,y))/radius;
	float r=length(p);
	float aa=clamp(.66*pixel/radius,.001,.22);
	float mask=1.-smoothstep(1.-aa,1.+aa,r);
	float halo=.114*exp(-max(0.,r-1.)*4.1);
	vec3 outside=background+air+vec3(.6,.74,1.)*halo;
	if(mask<=0.)return outside;
	float z=sqrt(max(.0001,1.-dot(p,p)));
	vec3 n=normalize(vec3(p,z));
	vec2 uv=vec2(.5+atan(n.x,n.z)/TAU,.5-asin(clamp(n.y,-1.,1.))/PI);
	// Filter in lunar angular units. The far limb is foreshortened.
	float lod=log2(max(1.,pixel*float(textureSize(luna,0).x)/(TAU*radius*max(.23,z))));
	vec3 sample_data=textureLod(luna,uv,max(0.,lod-.38)).rgb;
	vec3 east=normalize(vec3(n.z,0.,-n.x));
	vec3 north=cross(n,east);
	vec2 slopes=sample_data.gb*2.-1.;
	vec3 bump=normalize(n+1.35*(east*slopes.x+north*slopes.y));
	vec3 key=normalize(vec3(-.53,.31,.81));
	float mu=dot(n,key);
	float light=max(0.,dot(bump,key));
	float sunlight=pow(light,.54)*smoothstep(-.06,.12,mu);
	float terrain=clamp((sample_data.r-.14)*2.04,.15,1.45);
	vec3 earthshine=vec3(.043,.072,.15)*(.55+.45*z);
	vec3 surface=terrain*(earthshine+vec3(1.,.913,.744)*.96*sunlight);
	surface+=vec3(.038,.052,.091)*(.58+.42*z);
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Keep the bright highlands below the web renderer's LDR ceiling.
	surface/=vec3(1.)+.70*surface;
	#endif
	return mix(outside,surface,mask);
}

void sky(){
	vec3 d=normalize(horizon*EYEDIR);
	float h=max(d.y,0.);
	float s=clamp(dot(d,solar),0.,1.);
	float m=clamp(dot(d,lunar),0.,1.);
	// The sun-facing horizon retains the last blush of light while
	// the opposite horizon opens onto the stars.
	vec3 star_ray=normalize(celestial*EYEDIR);
	float night=space_view?1.:clamp(climate.y+climate.y*(1.-climate.y)*(.63-1.53*s),0.,1.);
	float warm=climate.z;
	float fog=space_view?0.:climate.w;
	float rain=space_view?0.:climate.x;
	float haze=pow(1.-h,8.);
	vec3 zenith=mix(vec3(.009,.085,.472),vec3(.082,.364,.998),pow(1.-h,1.84));
	vec3 daylight=mix(zenith,vec3(.565,.806,1.16),haze);
	vec3 blue=mix(vec3(.009,.078,.39),vec3(.060,.331,.952),pow(1.-h,1.73));
	daylight=mix(daylight,mix(blue,vec3(.31,.636,1.065),pow(1.-h,10.)),clear_day);
	vec3 twilight=mix(vec3(.087,.121,.31),vec3(.65,.284,.227),pow(1.-h,2.03));
	twilight+=vec3(1.78,.511,.077)*pow(s,3.8)*(.58+.62*haze);
	twilight+=vec3(.64,.25,.044)*haze;
	vec3 early=mix(vec3(.039,.112,.352),vec3(.553,.321,.598),pow(1.-h,2.13));
	early+=vec3(1.52,.489,.33)*pow(s,4.2)*(.55+.51*haze)+vec3(.437,.24,.184)*haze;
	twilight=mix(twilight,early,dawn);
	vec3 sky_color=mix(daylight,twilight,warm);
	vec3 sunshine=vec3(1.,.939,.71)*(.54*pow(s,14.)+.7*pow(s,100.)+4.*pow(s,930.)+10.*smoothstep(.99942,.9998,s));
	sky_color+=sunshine*(1.-.26*clear_day)*mix(vec3(1.),vec3(1.,.48,.16),warm)*(1.-rain);
	vec3 dark=mix(vec3(.004,.009,.039),vec3(.058,.102,.224),pow(1.-h,3.8));
	if(space_view)dark=vec3(.003,.008,.032)+vec3(1.,.76,.4)*(.08*pow(s,16.)+.5*pow(s,350.)+8.*smoothstep(.9994,.99983,s));
	float pixel=max(.00001,max(length(dFdx(star_ray)),length(dFdy(star_ray))));
	if(night>.001){
		float density;
		vec3 band=star_cloud(star_ray,pixel,density);
		// The curved horizon can sit below eye level. Air dims the stars
		// gradually without cutting a band out of the celestial sphere.
		float transmittance=space_view?.46:mix(.64,1.,smoothstep(-.22,.40,d.y))*(1.-.78*fog)*(1.-rain)*(1.-.92*pow(m,95.));
		vec3 points=vec3(0.);
		if(!AT_CUBEMAP_PASS && transmittance>.005){
			points=stars(star_ray,21.,.066,.00132,pixel,1.45)*5.9;
			points+=stars(star_ray,64.,.15,.00075,pixel,.79)*2.84;
			points+=stars(star_ray,166.,.245,.00045,pixel,.22)*1.36;
			points+=stars(star_ray,333.,.535,.00030,pixel,0.)*(.56+density*4.);
		}
		dark+=transmittance*(band+points);
		// Sporadic trails, staggered so only one crosses the field at a time.
		for(int i=0;i<3;i++){
			float ix=float(i);
			float progress=fract(seconds*.064+.337*ix+.069)*13.;
			vec3 origin=normalize(vec3(mix(-.8,.87,ix*.5),.8-.129*ix,i==2?1.:-1.));
			vec3 dir=normalize(vec3(.74,-.48,.08));
			vec3 head=normalize(origin+progress*dir*.67);
			vec3 glide=normalize(dir-head*dot(head,dir));
			float along=dot(head-star_ray,glide);
			float dist=abs(dot(star_ray,cross(head,glide)));
			float streak=exp(-dist*dist*395000.)*exp(-abs(along)*14.)*step(-.003,along);
			dark+=vec3(1.15,1.83,2.35)*streak*smoothstep(.96,1.,dot(head,star_ray))*(1.-smoothstep(.55,1.,progress));
		}
		dark=moonlight(dark,d,m,pixel);
	}
	sky_color=mix(sky_color,dark,night);
	vec3 wet=mix(vec3(.112,.176,.25),vec3(.53,.623,.682),pow(1.-h,2.6));
	wet=mix(wet,wet*vec3(.92,.623,.554),warm);
	wet=mix(wet,vec3(.007,.017,.045)+haze*vec3(.042,.057,.095),night);
	sky_color=mix(sky_color,wet,rain*mix(.965,1.,night));
	sky_color=mix(sky_color,vec3(.826,.86,.847)*((1.-night)*.92+.08),fog*(.035+.23*(1.-smoothstep(-.08,.28,d.y))));
	// Ground tint is for reflection probes only, never the visible night sky.
	float ground=space_view?0.:(AT_CUBEMAP_PASS?1.:1.-smoothstep(0.,.08,night));
	sky_color=mix(sky_color,vec3(.148,.216,.067)*(1.-.923*night),ground*smoothstep(.22,.63,-d.y));
	#ifdef CURRENT_RENDERER
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Reproduce the desktop midtones on the compatibility renderer's LDR sky.
	vec3 ldr=max(sky_color,vec3(0.));
	vec3 day_grade=mix(pow(ldr,vec3(.62)),pow(ldr,vec3(.55))*vec3(.92,1.075,.952),clear_day);
	vec3 night_grade=pow(ldr,vec3(.523))*vec3(1.18,1.19,1.20);
	sky_color=mix(day_grade,night_grade,night);
	#endif
	#endif
	COLOR=sky_color;
}
