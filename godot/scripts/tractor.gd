extends RefCounted
## The wheel and grips share one transform. Sleeves always reach the moving wrists.
var rig: Node3D
var parts := {}
var anchors: Array[Vector3] = []
var lamps: Array[SpotLight3D] = []
var bounce_light=OmniLight3D.new()
var corona=ShaderMaterial.new()
var scarf_yaw=-1.19
const NECK_LIMIT=PI*.5
const LOOK_LIMIT=PI*5./6.
const SPINE=Vector3(0.,1.04,.515)
var look_yaw:=0.
var body_yaw:=0.
var forward_plus=RenderingServer.get_current_rendering_method()=="forward_plus"

func _init(node,kit,data):
	rig=kit.make("mower")
	node.add_child(rig)
	for item in rig.find_children("*","Node3D"):
		parts[str(item.name)]=item
	for a in data.anchors:
		anchors.append(Vector3(a[0],a[1],a[2]))
	# Warm bounce off the red bonnet, restricted to the rider's render layer.
	rig.add_child(bounce_light)
	bounce_light.name="ReflectedLight"
	bounce_light.position=Vector3(-.48,1.815,-.715)
	bounce_light.omni_range=2.16
	bounce_light.omni_attenuation=1.37
	bounce_light.light_specular=.38
	bounce_light.light_cull_mask=2
	bounce_light.light_volumetric_fog_energy=0.
	corona.shader=preload("res://shaders/headlamp.gdshader")
	var glow_quad=QuadMesh.new()
	glow_quad.size=Vector2.ONE*.79
	for s in [-1.0,1.0]:
		var halo=MeshInstance3D.new()
		halo.mesh=glow_quad
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position=Vector3(s*.245,.836,-1.227)
		halo.material_override=corona
		rig.add_child(halo)
		var lamp=SpotLight3D.new()
		rig.add_child(lamp)
		lamp.position=Vector3(s*.245,.839,-1.246)
		lamp.rotation=Vector3(-.216,-s*.095,0)
		lamp.light_color=Color("ffd992")
		lamp.spot_range=14
		lamp.spot_angle=34
		lamp.spot_angle_attenuation=1.55
		lamp.spot_attenuation=.83
		lamp.shadow_enabled=false
		lamps.append(lamp)

func look_around(yaw:float,dt:float,active:bool):
	if not active:
		look_yaw=0.
		body_yaw=0.
		return
	# Keep the chosen shoulder near the rear seam. Crossing it should bring
	# the gaze back through forward, never twist the neck through the back.
	if absf(yaw)>deg_to_rad(174.) and look_yaw*yaw<0.:
		yaw=-yaw
	var target=clampf(yaw,-LOOK_LIMIT,LOOK_LIMIT)
	var step=(target-look_yaw)*(1.-exp(-dt*12.))
	look_yaw+=clampf(step,-dt*5.2,dt*5.2)
	# The neck leads. From 30 to 150 degrees the shoulders gradually take
	# over, ending at 60 degrees of torso motion and 90 at the neck.
	var shoulder=maxf(0.,absf(look_yaw)-deg_to_rad(30.))
	body_yaw=signf(look_yaw)*shoulder*shoulder/deg_to_rad(240.)

func update(t:float,steer:float,speed:float,meters:float,fp:bool,night:float,blade:bool,celebrate:=0.0,solar_hour:=11.,air:=Vector3.BACK,intro:=false,dt:=.01667):
	var pace=minf(1.,absf(speed)*.19)
	var bounce=sin(t*2.2)*.004+sin(meters*6.16)*.004*pace
	for id in ["farmer","ScarfTop","ScarfLow","head"]:
		parts[id].visible=not fp
	bounce_light.visible=not fp
	bounce_light.light_energy=lerpf(.406,.294,night) if forward_plus else lerpf(.129,.19,night)
	bounce_light.light_color=Color("ffe7c4").lerp(Color("ffb869"),night)
	corona.set_shader_parameter("energy",.116+night*1.92)
	var twist=Basis(Vector3.UP,body_yaw)
	var pivot=SPINE+Vector3(-steer*.022,bounce,0)
	var torso=Transform3D(twist,pivot-twist*SPINE)
	parts.farmer.transform=torso
	parts.head.position=torso*Vector3(-steer*.012,1.747,.515)
	var idle=(-steer*.34+.083*sin(t*.91))*(1.-smoothstep(0.,.65,absf(look_yaw)))
	var neck=clampf(look_yaw-body_yaw+idle,-NECK_LIMIT,NECK_LIMIT)
	parts.head.rotation=Vector3(-.015+.022*sin(t*1.81)+.078*celebrate,clampf(body_yaw+neck,-LOOK_LIMIT,LOOK_LIMIT),.095*steer+.026*sin(t*1.15)-.144*celebrate)
	var blink=1.-.93*pow(maxf(0.,cos(t*1.51+.271*sin(t*.62)+2.214)),390.)
	parts.EyeL.scale.y=blink
	parts.EyeR.scale.y=blink
	# Project the prevailing breeze into the driver's local frame. As the
	# tractor picks up speed the loose ends stream toward the rear axle.
	var apparent=air+Vector3.BACK*(.92+speed*.352)
	var heading=clampf(atan2(apparent.x,maxf(.19,apparent.z)),-.82,.998)-.918
	if intro:heading=-1.19
	scarf_yaw=lerp_angle(scarf_yaw,heading,1.-exp(-dt*4.4))
	for i in 2:
		var tail=parts.ScarfTop if i==0 else parts.ScarfLow
		tail.position=torso*Vector3(.064,1.456,.728)
		tail.rotation.x=-.037-.143*pace-.14*sin(t*2.91+i*.79)-.09*pace*sin(10*t+i*.52)
		tail.rotation.y=scarf_yaw-.151*sin(t*1.58+i*.4)+.162*i
		tail.rotation.z=-.104+.14*steer+.146*sin(t*3.5+.73*i)
	parts.steering.rotation.z=-steer*.62
	parts.HourHand.rotation.z=-solar_hour*TAU/12.
	parts.MinuteHand.rotation.z=-fposmod(solar_hour,1.)*TAU
	parts.hand.rotation.z=2.17-4.34*minf(1.,absf(speed)*.15)
	parts.lamp.visible=blade
	for i in 2:
		var arm=parts["Arm"+str(i)]
		arm.position=torso*Vector3((i*2-1)*.241,1.304,.472)
		var delta:Vector3=parts.mount.transform*parts.steering.transform*anchors[i]-arm.position
		arm.basis=Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(1,delta.length()/.65,1))
	for name in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
		var wheel=parts[name]
		var front=name.begins_with("Front")
		wheel.rotation.y=-steer*.47 if front else 0.0
		wheel.get_child(0).rotation.x=-meters/(.221 if front else .314)
	for lamp in lamps:
		lamp.visible=night>.009
		lamp.light_energy=(9.2 if forward_plus else 7.6)*night
		lamp.light_volumetric_fog_energy=.31
