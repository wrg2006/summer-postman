// Trace the line to a warm interior source back through a four-pane opening.
// This works on curved terrain, individual grass tips and moving receivers.
uniform mat4 room0;
uniform mat4 room1;
uniform mat4 room2;
uniform vec3 room_energy;
uniform mat4 mill_room;
uniform float mill_energy=0.;
float aperture(vec3 p,float center){
	float z=p.z;
	float fall=1.62/(1.62+z);
	vec2 glass=abs(vec2((p.x-center)*fall,(p.y-2.59)*fall+.95));
	float penumbra=.018+.018*z;
	vec2 edge=smoothstep(vec2(.45,.55)-penumbra,vec2(.45,.55)+penumbra,glass);
	float mask=(1.-edge.x)*(1.-edge.y);
	float bars=smoothstep(.018-penumbra*.16,.061+penumbra,min(glass.x,glass.y));
	float soft=exp(-dot(glass,glass)*3.2);
	return (.84*mask*(.14+.86*bars)+.23*soft)*(1.-smoothstep(3.1,6.6,z))*(.67+fall);
}
float house_beam(vec3 p){
	if(abs(p.x)>10. || abs(p.z)>10. || p.y>3.3 || p.y< -1.85)return 0.;
	float power=0.;
	float z=abs(p.z)-2.082;
	if(z>0. && z<6.6){
		float spacing=p.z>0.?1.683:1.765;
		power=aperture(vec3(p.xy,z),spacing)+aperture(vec3(p.xy,z),-spacing);
		if(p.z<0.)power+=aperture(vec3(p.xy,z),0.);
	}
	float x=abs(p.x)-3.037;
	if(x>0. && x<6.6){
		power+=aperture(vec3(p.zy,x),.901)+aperture(vec3(p.zy,x),-.901);
	}
	return power;
}
float mill_beam(vec3 p){
	if(abs(p.x)>8. || abs(p.z)>8. || p.y>5.2 || p.y< -1.2)return 0.;
	// Fold the five radial faces onto the closest window's tangent plane.
	vec2 radial=vec2(abs(p.x),p.z);
	vec2 face=vec2(0.,1.);
	vec2 a=vec2(.9510565,.309017);
	vec2 b=vec2(.5877853,-.809017);
	if(dot(a,radial)>radial.y)face=a;
	if(dot(b,radial)>dot(face,radial))face=b;
	float x=dot(radial,vec2(face.y,-face.x));
	float z=dot(radial,face);
	if(p.y>2.87){
		// The gallery intercepts the upstairs spill before it hits the grass.
		vec3 delta=vec3(x,p.y-4.10,z-1.35);
		float wall=.98*exp(-dot(delta,delta)*2.45);
		float sill=exp(-x*x*4.-abs(z-1.67)*3.3);
		return wall+.58*sill;
	}
	if(face.x==0. || z<1.36)return 0.;
	float d=max(0.,z-1.57);
	// Map the narrower mill aperture to the same light profile as a cottage.
	return aperture(vec3(x*1.88,(p.y-1.58)*1.25+1.64,d*1.13),0.)*.96;
}
vec3 window_spill(vec3 point){
	float e=0.;
	if(room_energy.x>.001)e+=room_energy.x*house_beam((room0*vec4(point,1.)).xyz);
	if(room_energy.y>.001)e+=room_energy.y*house_beam((room1*vec4(point,1.)).xyz);
	if(room_energy.z>.001)e+=room_energy.z*house_beam((room2*vec4(point,1.)).xyz);
	if(mill_energy>.001)e+=mill_energy*mill_beam((mill_room*vec4(point,1.)).xyz);
	return vec3(1.,.48,.112)*min(e,1.42);
}
