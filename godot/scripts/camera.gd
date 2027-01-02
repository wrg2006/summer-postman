extends RefCounted
const Geo=preload("res://scripts/globe.gd")
const NORMAL=5.5
const MINI_DEFAULT=16.2
const MINIMUM=3.5
const MAXIMUM=20.
const CLOSE=1.32
const MIN_SENSE=.01
const FIRST_DEFAULT=.20
const ORBIT_DEFAULT=.12
const OLD_DEFAULT=.45
var cam:Camera3D
var attr=CameraAttributesPractical.new()
var forward_plus=RenderingServer.get_current_rendering_method()=="forward_plus"
var third=false
var miniature=false
var mini_zoom=MINI_DEFAULT
var mini_distance=MINI_DEFAULT
var mini_mix=0.
var tilt_filter:ColorRect
var fixed_gaze=false
var yaw=0.
var desired_yaw=0.
var pitch=0.
var desired_pitch=0.
var distance=5.5
var zoom=5.5
var sensitivity=FIRST_DEFAULT
var orbit_sensitivity=ORBIT_DEFAULT
var stick_sensitivity=OLD_DEFAULT
var spin=0.
var tilt=0.
var photo=false
var orbit_before=[]
var portrait_zoom=2.83
var portrait_height=1.48
var portrait_fov=34.
var blur=.34
var drift=0.
var rolling=0.
var bob=0.
var edge=0.
var sky_frame=Basis.IDENTITY
var horizon=Basis.IDENTITY
var shoulder=0.
var animate=true

func _init(lens):
	cam=lens
	cam.attributes=attr
	if not forward_plus:
		# Compatibility lacks native DOF. Draw after the world and before the HUD.
		tilt_filter=ColorRect.new()
		tilt_filter.mouse_filter=Control.MOUSE_FILTER_IGNORE
		tilt_filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tilt_filter.material=ShaderMaterial.new()
		tilt_filter.material.shader=preload("res://shaders/miniature.gdshader")
		tilt_filter.hide()
		cam.add_child(tilt_filter)

func reset():
	mini_mix=0.
	third=false
	fixed_gaze=false
	photo=false
	yaw=0.
	pitch=0.
	desired_yaw=0.
	desired_pitch=0.
	distance=zoom
	tilt=0.
	spin=0.
	edge=0.
	rolling=0.
	bob=0.
	drift=0.

func change_view():
	# Transition within each camera mode. Never cross the rider's head.
	third=not third
	mini_mix=1. if miniature and third else 0.
	fixed_gaze=false
	yaw=0.
	pitch=0.
	desired_yaw=0.
	desired_pitch=0.
	distance=zoom
	edge=0.

func turn(front:bool):
	if not third and not photo:
		change_view()
	var show_front=front and (cos(desired_yaw)>-.996 or (not photo and not fixed_gaze))
	if not photo:fixed_gaze=true
	desired_yaw=yaw+wrapf((PI if show_front else 0.)-yaw,-PI,PI)
	desired_pitch=0.
	edge=0.

func rider_yaw()->float:
	# F and R frame a forward-facing driver until the player orbits again.
	if fixed_gaze and absf(sin(desired_yaw))>.10:fixed_gaze=false
	return 0. if fixed_gaze else wrapf(yaw,-PI,PI)

func load_sensitivity(prefs:ConfigFile):
	# Older versions shared a single value across both views and the right stick.
	stick_sensitivity=clampf(prefs.get_value("play","sensitivity",OLD_DEFAULT),.2,1.)
	var first=FIRST_DEFAULT if is_equal_approx(stick_sensitivity,OLD_DEFAULT) else stick_sensitivity
	sensitivity=clampf(prefs.get_value("play","mouse_first",first),MIN_SENSE,1.)
	orbit_sensitivity=clampf(prefs.get_value("play","mouse_third",ORBIT_DEFAULT),MIN_SENSE,1.)

# Give slow settings more room on the track, keeping degrees per pixel linear in the displayed percentage.
static func sense_at(position:float)->float:
	var p=clampf(position,0.,1.)
	return snappedf(lerpf(MIN_SENSE,1.,p*p),.01)

static func sense_position(value:float)->float:
	return sqrt(clampf(inverse_lerp(MIN_SENSE,1.,value),0.,1.))

func motion(pixels:Vector2, touchscreen:=false):
	var gain=(orbit_sensitivity if third or photo else sensitivity)*.0031
	if touchscreen:
		gain=4.0/minf(cam.get_viewport().get_visible_rect().size.x,cam.get_viewport().get_visible_rect().size.y)
		if photo:gain*=.87
	_look(pixels*gain)

func stick_motion(axis:Vector2,dt:float):
	_look(axis*(dt*1190.*.0031*stick_sensitivity))

func _look(delta:Vector2):
	desired_yaw-=delta.x
	if not (third or photo): desired_yaw=clampf(desired_yaw,-PI+.036,PI-.036)
	desired_pitch=clampf(desired_pitch-delta.y*.81,-1.2 if photo else -.89,.47 if photo else 1.33)

func scroll(steps:float):
	if photo: portrait_zoom=clampf(portrait_zoom*exp(steps*.093),CLOSE,17.)
	elif third and miniature: mini_zoom=clampf(mini_zoom*exp(steps*.099),10.,24.)
	elif third: zoom=clampf(zoom*exp(steps*.099),MINIMUM,MAXIMUM)

func zoom_default():
	if photo:
		portrait_zoom=2.83
		portrait_height=1.48
		portrait_fov=34.
		shoulder=0.
	elif third and miniature: mini_zoom=MINI_DEFAULT
	else: zoom=NORMAL

func follow_distance()->float:
	return lerpf(distance,mini_distance,mini_mix) if third and not photo else distance

func use_photo(start:bool):
	if start==photo: return
	photo=start
	edge=0.
	if start:
		orbit_before=[yaw,pitch,desired_yaw,desired_pitch,distance]
		preset(0)
		yaw=desired_yaw
		pitch=desired_pitch
		distance=portrait_zoom
	else:
		yaw=orbit_before[0]
		pitch=orbit_before[1]
		desired_yaw=orbit_before[2]
		desired_pitch=orbit_before[3]
		distance=orbit_before[4]
		shoulder=0.

func preset(which:int):
	# Angle, range, focus height, lens, pitch, lateral film offset.
	var values=[
		[-2.55,3.8,1.29,36.,.057,-.02],
		[3.14159,2.16,1.667,36.,.008,0.],
		[.163,1.95,1.62,38.,-.066,.157],
		[.71,5.12,1.1,46.,-.157,.11],
		[-2.35,5.35,1.1,34.,-.12,0.],
	][which]
	desired_yaw=yaw+wrapf(values[0]-yaw,-PI,PI)
	portrait_zoom=values[1]
	portrait_height=values[2]
	portrait_fov=values[3]
	desired_pitch=values[4]
	shoulder=values[5]

func _focus(enable,focus,strength):
	if not forward_plus: return
	attr.dof_blur_far_enabled=enable and strength>.001
	attr.dof_blur_near_enabled=enable and strength>.001 and focus>1.3
	if not enable:return
	attr.dof_blur_far_distance=focus+.56
	attr.dof_blur_far_transition=clampf(focus*1.06,1.75,9.)
	attr.dof_blur_near_distance=maxf(.05,focus-.79)
	attr.dof_blur_near_transition=maxf(.06,focus-.52)
	attr.dof_blur_amount=strength

func _miniature_view(dt:float,absolute:Vector3,up:Vector3,f:Vector3,aspect:float):
	mini_distance=Geo.tween(mini_distance,mini_zoom,13.,dt)
	var angle=clampf(.63-pitch*.52,.32,1.18)
	var axis=f.rotated(up,yaw)*cos(angle)-up*sin(angle)
	var aim=absolute+up*1.35-f*.498
	var eye=aim-axis*mini_distance
	var frame=Basis.looking_at(axis,up)
	cam.global_transform=cam.global_transform.interpolate_with(Transform3D(frame,eye),mini_mix)
	cam.fov=lerpf(cam.fov,39.+13.*(1.-smoothstep(.55,1.,aspect)),mini_mix)
	# Axial depth stays locked to the vehicle, even during orbit and zoom.
	var focus=(cam.global_position-absolute-up*.97).dot(cam.global_basis.z)
	if forward_plus:
		attr.dof_blur_far_enabled=true
		attr.dof_blur_near_enabled=true
		attr.dof_blur_far_distance=focus+1.35
		attr.dof_blur_near_distance=focus-1.55
		attr.dof_blur_far_transition=maxf(4.,focus*.48)
		attr.dof_blur_near_transition=maxf(5.,focus*.68)
		attr.dof_blur_amount=.28*mini_mix
	else:
		tilt_filter.show()
		tilt_filter.material.set_shader_parameter("strength",mini_mix)
		tilt_filter.material.set_shader_parameter("band",clampf(2./mini_distance,.105,.20))

func update(t:float,dt:float,mode:String,drive,pose:Basis):
	if tilt_filter and (not third or photo or mode!="play"):tilt_filter.hide()
	var absolute=pose.y*Geo.R
	var up=pose.y
	var f=-pose.z
	var right=pose.x
	var aspect=cam.get_viewport().get_visible_rect().size.aspect()
	var overview=mode in ["map","finish"]
	var portrait=aspect<.86
	var night_map=mode=="finish"
	var forward=drive.north.slide(up).normalized()
	horizon=Geo.frame(up,forward)
	sky_frame=horizon
	cam.h_offset=0.
	cam.v_offset=0.
	cam.far=2700. if overview else 1000.
	if mode=="title":
		var small=aspect<1.12
		var a=sin(t*.17)*.116
		cam.fov=54. if small else 43.
		var focus=absolute+up*(1.33 if not small else 1.735)
		var dist=5.13 if not small else 4.74/minf(1.,aspect*1.62)
		var towards=f.rotated(up,-2.237+a)
		cam.global_position=absolute-towards*dist+up*(1.764+.1*sin(t*.33))
		cam.look_at(focus,up)
		cam.h_offset=0. if small else -dist*minf(.312,aspect*.166)
		_focus(not small,dist,.146)
		return
	if overview:
		if night_map: spin+=dt*.18
		var toward=up*cos(spin)+f*sin(spin)
		var above=f*cos(spin)-up*sin(spin)
		var eye=(toward*cos(tilt)+right*sin(tilt)).normalized()
		cam.fov=53.
		cam.global_position=eye*(Geo.R*(3.13 if night_map else 2.83)/minf(1.,aspect))
		cam.look_at(Vector3.ZERO,above)
		sky_frame=Geo.frame(above,-eye)
		if night_map:
			if aspect>1.12: cam.h_offset=Geo.R*minf(aspect*.609,1.96)
			else: cam.v_offset=Geo.R*.532/minf(1.,aspect)
		_focus(false,0.,0.)
		return
	if mode=="play" or photo:
		if edge!=0: desired_yaw+=edge*dt*minf(orbit_sensitivity/OLD_DEFAULT,1.)
		var rate=17. if photo else 23.
		yaw+=clampf((desired_yaw-yaw)*(1.-exp(-dt*rate)),-dt*8.6,dt*8.6)
		if absf(yaw)>TAU*32.:
			var wrap=roundf(yaw/TAU)*TAU
			yaw-=wrap
			desired_yaw-=wrap
		pitch=Geo.tween(pitch,desired_pitch,rate,dt)
	var motion=clampf(absf(drive.speed)/5.6,0.,1.)
	var intensity=motion if animate else 0.
	bob=Geo.tween(bob,(.009*sin(drive.odometer*6.36)+.006*sin(t*19.)+.018*drive.impact)*intensity,19,dt)
	rolling=Geo.tween(rolling,-drive.steering*intensity*.031,7.,dt)
	drift=Geo.tween(drift,drive.steering*intensity,4.7,dt)
	if photo:
		distance=Geo.tween(distance,portrait_zoom,13.,dt)
		var look=f.rotated(up,yaw)
		var aim=absolute+up*portrait_height+pose.z*.498
		var v=clampf(pitch,-1.34,asin(clampf((portrait_height-.165)/distance,-.999,.999)))
		var dir=look*cos(v)+up*sin(v)
		cam.global_position=aim-dir*distance
		cam.look_at(aim,up)
		cam.h_offset=shoulder
		var vertical_wide=10.*(1.-smoothstep(.98,1.43,portrait_height)) if portrait else 0.
		cam.fov=portrait_fov+((16.+vertical_wide) if portrait else 0.)
		_focus(true,distance,blur)
		return
	var target=1. if third and miniature else 0.
	mini_mix=move_toward(mini_mix,target,dt*3.6) if animate else target
	if mini_mix==0.:
		if tilt_filter:tilt_filter.hide()
		_focus(false,0.,0.)
	if not third:
		cam.global_transform=Transform3D(pose,absolute+up*(1.637+.51*bob)-f*.469)
		cam.rotate_object_local(Vector3.UP,yaw)
		cam.rotate_object_local(Vector3.RIGHT,-.179+pitch)
		cam.rotate_object_local(Vector3.BACK,rolling*.49)
		cam.fov=(75. if portrait else 64.)+intensity*1.55
	else:
		distance=Geo.tween(distance,zoom,13.,dt)
		if absf(distance-zoom)<.003: distance=zoom
		var close=1.-smoothstep(MINIMUM,NORMAL,distance)
		var wide=smoothstep(6.,MAXIMUM,distance)
		var front=smoothstep(.13,.87,-cos(yaw))*(1.-smoothstep(6.,10.,distance))
		var look=f.rotated(up,yaw+.081*drift*(1.-front))
		var center=absolute+up*(1.093+close*.065)
		var rise=lerpf(atan((.362+.341*distance+wide*3.48+close*.26)/distance),deg_to_rad(16.25),front)
		rise=clampf(rise-pitch*.55,deg_to_rad(10.),deg_to_rad(48.))
		cam.global_position=center-look*distance+up*(distance*tan(rise)+bob)
		cam.look_at(center+look*distance*lerpf(.33-close*.114,.043,front),up)
		cam.rotate_object_local(Vector3.BACK,rolling*.46)
		cam.fov=(60. if portrait else 55.8)+wide*4.+close*2.9-4.2*front+intensity*1.25
		if mini_mix>0.:_miniature_view(dt,absolute,up,f,aspect)
