shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,fog_disabled;
global uniform float cloud_cover;
// Painted RGBA, sampled as sRGB bytes on both renderers. Convert only the
// pigment here; alpha is optical coverage, not part of the colour transfer.
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 solar;
uniform vec3 lunar;
uniform vec4 climate;
uniform float seconds;
uniform bool portrait;
uniform bool volume_active;
uniform int brush;
uniform float rate;
uniform float travel;
uniform float clear_day;
uniform vec4 discharge;
uniform mat3 horizon = mat3(1.);
uniform float dawn;
uniform bool wisps;
uniform vec4 front_rain;
uniform vec4 front_mist;
uniform vec4 front_clear;
varying vec3 ray;
varying float visibility;
varying vec3 front_delta;
void vertex(){
	// The normal stores the radial direction of the bank, z its shell
	// radius and xy its physical extents. Only the card faces the viewer.
	mat3 orbit=mat3(MODEL_MATRIX);
	vec3 center=orbit*(NORMAL*VERTEX.z);
	vec3 local=horizon*(center-CAMERA_POSITION_WORLD);
	vec3 dir=normalize(local);
	// Interpolate neighboring weather at each bank's heading. Squared
	// tangent weights vanish smoothly at the zenith and between quadrants.
	vec4 weights=max(vec4(dir.x,-dir.x,dir.z,-dir.z),vec4(0.));
	weights*=weights;
	front_delta=vec3(dot(weights,front_rain),dot(weights,front_mist),dot(weights,front_clear));
	vec3 right=vec3(-dir.z,0.,dir.x);
	right/=max(length(right),.0001);
	visibility=smoothstep(-.76,-.33,dir.y);
	// Accents share the same sky in both modes. Only the lightweight
	// renderer needs the large painted banks. Collapse them before shading.
	if(volume_active && brush<5)visibility=0.;
	// Broad horizontal formations belong to the distant horizon.
	if(brush==2 || brush==0 || brush==3)visibility*=1.-smoothstep(.16,.50,dir.y);
	if(brush==6)visibility*=smoothstep(.16,.91,climate.y)*(1.-smoothstep(.02,.27,dir.y));
	if(brush==7)visibility*=smoothstep(.17,.84,climate.x+.94*front_delta.x)*(1.-smoothstep(.015,.19,abs(dir.y)));
	if(wisps && UV2.y>.5){
		// Wisps can travel directly overhead. Their tangents are transported
		// with the orbit, so a zenith crossing has no roll singularity.
		float bearing=UV2.x-PI;
		vec3 tangent=horizon*orbit*vec3(cos(bearing),0.,sin(bearing));
		right=normalize(tangent-dir*dot(tangent,dir));
	}else{
		// Vertical cumulus dissipate before reaching the zenith.
		visibility*=1.-smoothstep(.71,.994,dir.y);
	}
	vec3 up=cross(right,dir);
	vec3 offset=right*VERTEX.x+up*VERTEX.y;
	ray=local+offset;
	VERTEX=NORMAL*VERTEX.z+transpose(orbit)*transpose(horizon)*offset;
	if(visibility<.001)VERTEX=NORMAL*VERTEX.z;
}
void fragment(){
	vec2 p=UV;
	if(COLOR.g>.5 && brush!=7)p.x=1.-p.x;
	float phase=UV2.x+rate*73.;
	float beat=.10*seconds+.06*travel+phase;
	vec2 curl=vec2(sin(p.y*8.7+beat+.53*sin(p.x*13.-beat)),cos(p.x*10.1-beat*.83+p.y*3.8));
	curl+=.29*vec2(sin(26.*p.y+beat*1.52),cos(31.*p.x+beat*1.35));
	// Hold the margins fixed to avoid pulling in the transparent border.
	p+=curl*(portrait?.007:.012)*4.*p*(1.-p);
	float slot=floor(COLOR.r*8.+.5);
	vec2 grid=vec2(2.,portrait?2.:4.);
	vec2 cell=vec2(mod(slot,2.),floor(slot*.5));
	vec2 margin=vec2(8.)*grid/vec2(textureSize(atlas,0));
	vec2 st=(cell+mix(margin,1.-margin,vec2(p.x,1.-p.y)))/grid;
	vec4 cloud=texture(atlas,st);
	if(cloud.a<.003)discard;
	float rain_band=clamp(climate.x+.54*front_delta.x,0.,1.);
	float mist_band=clamp(climate.w+.5*front_delta.y,0.,1.);
	// Thin out fringes on the clear side without making solid night
	// silhouettes translucent or overriding a manually cleared sky.
	cloud.a*=1.-.38*max(front_delta.z,0.);
	vec3 d=normalize(ray);
	float side=dot(vec3(-d.z,0.,d.x),solar)/max(length(d.xz),.001);
	float s=max(0.,dot(d,solar));
	float m=max(0.,dot(d,lunar));
	// Keep the painted valleys and small brush strokes. A broad, moving
	// light gradient along the bank adds the solar direction to the wash.
	vec3 pigment=pow(max(cloud.rgb,vec3(0.)),vec3(2.2));
	float luma=dot(cloud.rgb,vec3(.26,.64,.10));
	float t=smoothstep(.41,1.,luma);
	float gradient=clamp(.55+side*(UV.x-.5)*.78+(p.y-.5)*solar.y,0.,1.);
	float silver=pow(max(0.,1.-cloud.a),.72);
	float scatter=clamp(t*(.83+.29*gradient)+.08*silver,0.,1.);
	vec3 c=pigment*(.76+.41*gradient+.20*t);
	float haze=1.-smoothstep(-.11,.23,d.y);
	c=mix(c,vec3(.48,.724,.987),haze*.49);
	c+=vec3(.15,.14,.12)*silver;
	float glint=pow(s,6.);
	float warm_light=pow(scatter,1.6)*(.62+.38*glint);
	vec3 tint=mix(vec3(.135,.073,.163),vec3(1.56,.67,.29),warm_light);
	tint+=vec3(.218,.082,.029)*(1.-p.y)+(.28+.62*glint)*silver*vec3(1.,.65,.42);
	tint+=glint*vec3(.67,.236,.085)*(.42+scatter);
	vec3 night=mix(vec3(.006,.012,.037),vec3(.056,.086,.176),scatter*.83+silver*.17);
	if(brush==6)night=pigment*vec3(.087,.147,.256)+vec3(.006,.009,.029);
	night+=vec3(.085,.135,.24)*pow(m,14.)*(cloud.g*.6+silver);
	night+=vec3(.43,.53,.65)*pow(m,114.)*silver;
	// The visible edge of the curved meadow drops below the local horizontal.
	// Blend the distant bases into atmospheric haze instead of a hard seam.
	night=mix(night,vec3(.058,.102,.224),(1.-rain_band)*.48*(1.-smoothstep(-.14,.085,d.y)));
	vec3 rose=mix(vec3(.148,.139,.349),vec3(1.36,.647,.68),scatter*(.73+.27*glint));
	rose+=vec3(.453,.244,.237)*silver+glint*vec3(.788,.419,.273)*(.4+scatter);
	c*=mix(vec3(1.),vec3(.72,.818,.955),(1.-scatter*scatter)*clear_day);
	c=mix(c,mix(tint,rose,dawn),climate.z);
	c=mix(c,night,climate.y);
	float alpha=COLOR.a*cloud.a;
	alpha*=1.-climate.z*(.72*pow(s,225.)+.16*pow(s,44.));
	vec3 storm=mix(vec3(.048,.077,.123),vec3(.42,.54,.66),pow(scatter,.87));
	storm=mix(storm,storm*vec3(1.,.57,.67)+vec3(.102,.045,.021)*glint,climate.z);
	storm=mix(storm,vec3(.005,.010,.031)+vec3(.012,.028,.05)*(scatter+pow(m,15.)),climate.y);
	// Sheet lightning is transmitted through actual cloud density. Adjacent
	// layers share the sky-space light source; clear pixels stay untouched.
	if(discharge.w>.001){
		vec3 axis=discharge.xyz;
		vec3 lateral=vec3(-axis.z,0.,axis.x)/max(length(axis.xz),.001);
		vec3 offset=d-axis;
		vec2 q=vec2(dot(offset,lateral),dot(offset,cross(lateral,axis)));
		q.y+=.031*sin(q.x*19.+phase)+.012*cos(q.x*48.+3.*cloud.b);
		float radius2=dot(q*vec2(.69,1.12),q)+2.*pow(1.-clamp(dot(d,axis),0.,1.),2.);
		float veil=clamp(.14+.64*cloud.g+.32*cloud.b+.21*silver,0.,1.);
		float aura=exp(-radius2*18.);
		float core=exp(-radius2*82.);
		float pulse=discharge.w*mix(1.,.54,climate.y);
		vec3 violet=vec3(.39,.43,1.)*.46*aura;
		vec3 ice=vec3(.72,.845,1.)*core*(.72+1.35*veil);
		storm+=(violet+ice)*pulse*(.32+.91*veil);
	}
	c=mix(c,storm,rain_band);
	alpha=mix(alpha,COLOR.a*cloud.a*.85,rain_band)*(1.-mist_band*.48);
	// Once stars appear, coverage comes from the moving cloud silhouette.
	// Do not fade solid cores for layer tint, sunset glare or atmospheric mist.
	float stellar=(1.-smoothstep(.014,.16,solar.y))*(1.-smoothstep(.92,1.,rain_band));
	float coverage=smoothstep(.045,.60,cloud.a);
	vec3 mist_light=mix(vec3(.76,.62,.62),vec3(.077,.103,.169),climate.y);
	c=mix(c,mist_light,stellar*mist_band*.43);
	if(UV2.y>.5){
		float rise=smoothstep(.015,.32,d.y);
		alpha*=rise;
		coverage*=smoothstep(-.08,.015,d.y);
	}
	alpha=mix(alpha,coverage,stellar);
	if(brush==1){
		alpha=cloud.a*COLOR.a*(1.-climate.y*.52)*(1.-rain_band*.8);
	}else if(brush==5){
		alpha=COLOR.a*cloud.a*(volume_active?.46:.76)*(1.-climate.y*.61)*(1.-rain_band*.52);
	}else if(brush==6){
		alpha*=1.-smoothstep(.025,.19,d.y);
	}else if(brush==7){
		// Rain hangs below distant fronts, thinning out inside local rain.
		float local_air=1.-smoothstep(.41,1.,climate.x)*.32;
		alpha=cloud.a*.71*local_air*(1.-smoothstep(.09,.24,d.y))*smoothstep(-.28,-.04,d.y);
		c=mix(mix(vec3(.135,.22,.32),pigment,.18),vec3(.043,.06,.12),climate.y);
	}
	// The compatibility renderer uses a linear tonemapper. Compress the white
	// shoulder before conversion so sunlit cloud ridges retain their texture.
	if(OUTPUT_IS_SRGB){
		vec3 hi=max(c-.42,vec3(0.));
		c=mix(c,c-hi+hi/(1.+1.23*hi),clear_day);
		c=pow(max(c,vec3(0.)),vec3(.4545));
	}
	ALBEDO=c;
	ALPHA=clamp(alpha,0.,1.)*visibility*cloud_cover;
}
