// All distances are metres. The cloud base is above the highest chase camera.
// Y is the vertical axis inside the painted tower volume.
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform sampler3D castle : filter_linear, repeat_disable;
uniform sampler2D fronts : filter_linear, repeat_enable;
uniform float radius;
uniform float extent;
uniform float travel;
uniform mat3 orbital;
uniform mat3 sun_frame;
uniform vec3 home;
uniform bool overview;
uniform vec4 forecast; // local rain, mist, clear fraction, regional influence
const float BASE = 29.;
const float TOP = 218.;

vec2 crossing(vec3 o,vec3 d,float r){
	float along=dot(o,d);
	float delta=r*r-dot(o,o)+along*along;
	float root=sqrt(max(0.,delta));
	return vec2(-along-root,-along+root);
}

vec3 air_mass(vec3 q){
	if(forecast.w<.001)return forecast.xyz;
	vec2 uv=vec2(atan(-q.z,q.y+.000001)/TAU,asin(clamp(q.x,-1.,1.))/PI)+.5;
	uv.y=clamp(uv.y,.01042,.98958);
	vec3 weather=textureLod(fronts,uv,0.).rgb;
	float blend=overview?1.:smoothstep(.015,.235,1.-dot(home,q));
	return mix(forecast.xyz,weather,blend*forecast.w);
}

// Partition directions into the twelve cells of a dodecahedron without
// longitude singularities. Each tower's support ends before its cell wall.
vec3 tower_axis(vec3 p){
	vec3 a=abs(p);
	const vec3 seed=vec3(.0,.5257311,.8506508);
	vec3 axis=dot(a,seed)>dot(a,seed.yzx)?seed:seed.yzx;
	if(dot(a,seed.zxy)>dot(a,axis))axis=seed.zxy;
	return axis*sign(p);
}

vec2 sample_field(vec3 pos,vec3 weather,bool fine){
	float h=length(pos)-radius;
	if(h<BASE || h>TOP)return vec2(0.);
	vec3 p=orbital*pos;
	vec3 axis=tower_axis(p);
	float unique=fract(dot(axis,vec3(13.7,37.15,17.6)));
	float height=128.+66.*unique;
	float lift=dot(p,axis)-radius-33.;
	vec3 lateral=p-axis*dot(p,axis);
	bool tower=dot(lateral,lateral)<.33*height*height && lift>0. && lift<height;
	if(!tower && h>113.)return vec2(0.);
	vec4 large=textureLod(vapor,p/315.+vec3(.022,travel*.0007,.15),0.);
	vec4 medium=textureLod(vapor,p/108.+vec3(.63,-travel*.0013,.08),0.);
	vec3 warp=vec3(large.a,medium.r,large.r)-.5;
	vec4 small=textureLod(vapor,p/45.+warp*.21+vec3(travel*.001,-travel*.005,.3),0.);
	float edge=(medium.g-.5)*.098+(small.g-.5)*.059+(small.b-.5)*.026;
	float pigment=.5;
	float mass=0.;
	if(tower){
		vec3 x=normalize(cross(axis,vec3(.31,.87,-.23)));
		vec3 z=cross(x,axis);
		vec3 uv=vec3(dot(lateral,x)/.88,lift,dot(lateral,z)/.82)/height+vec3(.5,0.,.5);
		uv+=warp*.067+(medium.gba-.5)*.034+(small.bga-.5)*.014;
		vec2 source=textureLod(castle,uv,0.).rg;
		mass=smoothstep(.089,.57,source.r+edge*2.*smoothstep(0.,.23,source.r));
		pigment=mix(.5,source.g,smoothstep(0.,.10,source.r));
	}
	// Low shelf and wind-sheared middle billows. A warped vertical envelope
	// makes the base flatter than the bubbly crown without slicing either.
	float rain=weather.x;
	float base=BASE+8.*large.a+6.*medium.r;
	float cap=68.+large.r*35.+13.*rain;
	float profile=smoothstep(base,base+12.,h)*(1.-smoothstep(cap-31.,cap,h));
	float body=.53*large.r+.30*large.g+.17*medium.r;
	float banks=(body+edge-.59+.175*rain-.22*weather.z-.25*(1.-profile))*9.;
	mass=max(mass,clamp(banks,0.,1.)*profile);
	if(fine && mass>.003){
		vec3 grain=textureLod(vapor,p/15.5+warp*.48+vec3(0.,-travel*.009,.0),0.).rgb;
		mass=max(0.,mass+.206*(grain.g-.5)+.115*(grain.b-.5));
		// Break up shadowed faces in world space. The inverted Worley
		// ridges carry a cooler pigment along the creases between lobes.
		float curl=.34*medium.g+.47*small.g+.19*grain.g;
		pigment+=.25*(smoothstep(.33,.61,curl)-.5)+.20*(grain.r-.5);
	}
	return vec2(mass*(1.-weather.z),pigment);
}
