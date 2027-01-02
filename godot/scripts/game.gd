extends Node3D
## The simulation, render interpolation and input are independent. No JavaScript,
## HTML view or WebView is involved in the native game.
const Island=preload("res://scripts/island.gd")
const Kit=preload("res://scripts/workshop.gd")
const Drive=preload("res://scripts/drive.gd")
const CameraRig=preload("res://scripts/camera.gd")
const Weather=preload("res://scripts/weather.gd")
const Meadow=preload("res://scripts/meadow.gd")
const Farm=preload("res://scripts/farm.gd")
const Tractor=preload("res://scripts/tractor.gd")
const Wildlife=preload("res://scripts/wildlife.gd")
const Sound=preload("res://scripts/soundscape.gd")
const Effects=preload("res://scripts/effects.gd")
const Snapshot=preload("res://scripts/snapshot.gd")
const HUD=preload("res://scripts/hud.gd")
const Geo=preload("res://scripts/globe.gd")
const SLIDERS=["hour","sense","orbit_sense","height","fov","blur"]
const STEER=["left","right","reverse_drive","throttle"]
var booting=true
var kit
var drive
var lens
var weather
var field
var farm
var window_light
var tractor
var fauna
var sfx
var effects
var ui
var mode="title"
var previous="title"
var from_time="title"
var elapsed=0.
var horn_time=0.
var zoom_time=0.
var celebration=0.
var quality=2
var web=OS.has_feature("web")
var touch=DisplayServer.is_touchscreen_available()
var input_free=false
var active_inputs={}
var drags={}
var pinch=0.
var ignore_next=0
var user_prefs=ConfigFile.new()
var benchmark=false
var photo_busy=false
var ultra_photo=false

func _ready():
	print("Summer Post Rider / ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method())
	var layout=Island.expand()
	drive=Drive.new(layout)
	kit=Kit.new()
	lens=CameraRig.new($Camera)
	weather=Weather.new($Sky,$Sun)
	field=Meadow.new($Planet,drive.track)
	farm=Farm.new($Planet/Props,kit,layout)
	tractor=Tractor.new($Tractor,kit,layout)
	fauna=Wildlife.new($Planet/Wildlife,kit,layout,drive)
	sfx=Sound.new(self)
	window_light=preload("res://scripts/window_light.gd").new(farm,kit,field)
	effects=Effects.new(self,field)
	weather.volumes.bind_shadows(kit,field)
	ui=HUD.new()
	$HUD.add_child(ui)
	ui.connect_game(self)
	ui.touch=touch
	drive.arrived.connect(_arrive)
	drive.collected.connect(_collect)
	booting=false
	get_viewport().size_changed.connect(on_resize)
	load_options()
	switch("title")
	render_step(0.)
	print("Ready / ",layout.objects.size()," landmarks / ",layout.animals.size()," animals / ",Geo.R*2,"m")

func load_options():
	user_prefs.load("user://settings.cfg")
	var sec="play"
	var initial=2 if web and not touch else weather.quality
	quality=clampi(user_prefs.get_value(sec,"quality",initial),0,2)
	lens.load_sensitivity(user_prefs)
	weather.set_planetary(user_prefs.get_value(sec,"planetary",true))
	weather.lightning.enabled=user_prefs.get_value(sec,"lightning",true)
	lens.animate=user_prefs.get_value(sec,"motion",true)
	lens.miniature=user_prefs.get_value(sec,"miniature",false)
	drive.guided=user_prefs.get_value(sec,"guide",true)
	sfx.sound=user_prefs.get_value(sec,"effects",true)
	sfx.music=user_prefs.get_value(sec,"music",true)
	apply_quality()

func save_options():
	if benchmark:return
	var options={"planetary":weather.planetary,"lightning":weather.lightning.enabled,"guide":drive.guided,
		"mouse_first":lens.sensitivity,"mouse_third":lens.orbit_sensitivity,"miniature":lens.miniature,
		"motion":lens.animate,"music":sfx.music,"effects":sfx.sound,"quality":quality}
	for id in options:user_prefs.set_value("play",id,options[id])
	user_prefs.save("user://settings.cfg")

func apply_quality():
	weather.set_quality(quality)
	field.set_quality(quality)
	var viewport=get_viewport()
	if weather.forward_plus:
		viewport.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
		viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
		viewport.scaling_3d_scale=[.78,.935,1.][quality]
	else:
		viewport.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
		viewport.scaling_3d_scale=scaled_resolution()
		if web:
			RenderingServer.directional_shadow_atlas_set_size([1024,2048,4096][quality],false)

func scaled_resolution():
	var target=[.82,.94,1.][quality]
	if web and quality<2:
		var pixels=maxf(1.,get_window().size.x*get_window().size.y)
		var budget=[920000.,1660000.][quality]
		target=clampf(sqrt(budget/pixels),.455,target)
	return target

func on_resize():
	if web and not booting:
		get_viewport().scaling_3d_scale=scaled_resolution()

func _exit_tree():
	if sfx:sfx.shutdown()
	if not benchmark:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not booting and not benchmark:
		if mode=="play":switch("pause")
		clear_controls()
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not booting:
		save_options()

func _collect(number):
	sfx.play("pickup",.165)
	celebration=1.
	ui.say("五封信齐啦，向小屋出发！" if number==5 else "收到第 %d 封信啦！"%number)

func _arrive():
	sfx.play("welcome",.145)
	lens.spin=0.
	lens.tilt=-.065
	switch("finish")

func new_trip(home:=false):
	drive.reset()
	weather.new_trip()
	sfx.clear_thunder()
	fauna.reset()
	lens.reset()
	zoom_time=0.
	horn_time=0.
	sfx.stop_calls()
	sfx.countdown=1.72
	ui.until=0.
	input_free=false
	switch("title" if home else "play")

func clear_controls():
	active_inputs.clear()
	drags.clear()
	pinch=0.
	lens.edge=0.
	ui.pressed=""

func set_mouse():
	lens.edge=0.
	var capture=mode=="play" and not touch and not input_free and not benchmark
	var new_mode=Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode!=new_mode:
		Input.mouse_mode=new_mode
		ignore_next=1 if capture else 0
	ui.pointer=Vector2(-999,-999)
	ui.hits.clear()
	ui.queue_redraw()

func switch(next):
	if next==mode and next!="title":return
	if next=="pause": previous=mode
	if next=="time": from_time=mode
	if next=="photo": lens.use_photo(true)
	if lens.photo and next not in ["photo","time"]: lens.use_photo(false)
	mode=next
	if mode=="play" and not Input.is_key_pressed(KEY_ALT):
		input_free=false
	clear_controls()
	ui.invisible=false
	ui.until=0.
	set_mouse()

func go_back():
	match mode:
		"title":switch("pause")
		"play":switch("pause")
		"pause":
			save_options()
			switch(previous)
		"time":switch(from_time)
		"map","photo":switch("play")
		"finish":action("free")

func action(id:String):
	match id:
		"start","restart":new_trip()
		"title":new_trip(true)
		"free":
			drive.speed=0.
			drive.cut=0.
			drive.prev=Geo.frame(drive.q,drive.f)
			switch("play")
			ui.say("信都送到了，继续兜风吧")
		"help","pause":switch("pause")
		"back","back2":go_back()
		"time":
			if mode=="time":go_back()
			elif mode in ["title","play","photo"]:switch("time")
		"regions":weather.regional=not weather.regional
		"sky0","sky1","sky2","sky3":weather.set_weather(int(id.right(1)))
		"time0","time1","time2","time3":
			weather.auto_cycle=false
			weather.at_time([6.,12.,18.,22.][int(id.right(1))])
		"lightning":
			weather.lightning.enabled=not weather.lightning.enabled
			save_options()
		"planet","fixed":
			weather.set_planetary(id=="planet")
			save_options()
		"cycle":weather.auto_cycle=not weather.auto_cycle
		"quality0","quality1","quality2":
			quality=int(id.right(1))
			apply_quality()
			save_options()
		"guide":drive.guided=not drive.guided
		"motion":lens.animate=not lens.animate
		"miniature":
			if mode!="pause" and not (mode=="play" and lens.third):return
			lens.miniature=not lens.miniature
			save_options()
			if mode=="play":ui.say("微缩视角" if lens.miniature else "普通跟车",1.5)
		"horn":
			if mode=="play" and horn_time<=0:
				horn_time=.85
				sfx.horn()
				fauna.horn(drive)
		"expand":
			var fullscreen=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"view":
			if mode!="play":return
			lens.change_view()
			zoom_time=0.
			ui.say(("单指环绕   双指缩放" if touch else "G 切换微缩    F 看正面    滚轮缩放") if lens.third else "驾驶视角",2.4)
		"reverse","rear":
			if mode in ["play","photo"]:
				lens.turn(id=="reverse")
				ui.until=0.
		"audio","music":
			if id=="audio":sfx.sound=not sfx.sound
			else:sfx.music=not sfx.music
			save_options()
		"map":
			if mode=="play":
				lens.spin=0.
				lens.tilt=0.
				switch("map")
			elif mode=="map":go_back()
		"photo":
			if mode=="photo":go_back()
			elif mode=="play":switch("photo")
		"clean":ui.invisible=not ui.invisible
		"pose0","pose1","pose2","pose3","pose4":lens.preset(int(id.right(1)))
		"snap":take_photo()
		"resolution":
			if mode=="photo" and not web and lens.forward_plus:
				ultra_photo=not ultra_photo
				var dims="3840 × 2160" if get_viewport().get_visible_rect().size.aspect()>=1. else "2160 × 3840"
				ui.say(("4K 相片    "+dims) if ultra_photo else "按窗口尺寸保存",1.6)
	ui.queue_redraw()

func take_photo():
	if photo_busy or mode!="photo":return
	photo_busy=true
	var shot:Image
	if ultra_photo and not web and lens.forward_plus:
		ui.say("正在拍摄 4K 相片…",4.)
		shot=await Snapshot.capture(self,$Camera,weather.volumes)
	else:
		ui.visible=false
		await RenderingServer.frame_post_draw
		shot=get_viewport().get_texture().get_image()
		ui.visible=true
	if not shot or shot.is_empty():
		photo_busy=false
		ui.say("未能获取画面，请用窗口尺寸再试")
		return
	var name="Summer_"+Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_msec()%1000)+".png"
	var result=OK
	if web:
		JavaScriptBridge.download_buffer(shot.save_png_to_buffer(),name,"image/png")
	else:
		var path=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("夏日邮差")
		if benchmark:path=ProjectSettings.globalize_path("res://../dev/port/screens/camera-test")
		result=DirAccess.make_dir_recursive_absolute(path)
		if result==OK: result=shot.save_png(path.path_join(name))
	ui.shutter=.96
	ui.say(("照片已下载" if web else "已保存到「图片 / 夏日邮差」") if result==OK else "保存失败，请检查图片目录")
	photo_busy=false

func held(id):
	return active_inputs.values().has(id)

func adjust(id,value):
	match id:
		"hour":
			weather.auto_cycle=false
			weather.at_time(snappedf(value*23.95,.05),true)
		"sense":lens.sensitivity=CameraRig.sense_at(value)
		"orbit_sense":lens.orbit_sensitivity=CameraRig.sense_at(value)
		"height":lens.portrait_height=.45+value*1.85
		"fov":lens.portrait_fov=20.+value*50.
		"blur":lens.blur=value*.86
	ui.queue_redraw()

func press_at(finger,pos):
	var id=ui.hit(pos)
	if id!="":
		active_inputs[finger]=id
		ui.pressed=id
		if id in SLIDERS:adjust(id,ui.slider_value(id,pos))
		elif id=="horn":action("horn")
		return
	if mode in ["map","play","photo"]:
		drags[finger]=pos
		if drags.size()==2:pinch=spread()

func spread():
	var p=drags.values()
	return maxf(4.,p[0].distance_to(p[1]))

func release_at(finger,pos):
	if active_inputs.has(finger):
		var id=active_inputs[finger]
		active_inputs.erase(finger)
		ui.pressed=""
		if id in ["sense","orbit_sense"]:save_options()
		if id==ui.hit(pos) and id not in SLIDERS and id not in STEER and id!="horn":action(id)
	if drags.has(finger):
		drags.erase(finger)
		pinch=0.
		if touch and mode=="play" and not lens.third:
			lens.desired_yaw=0.
			lens.desired_pitch=0.

func drag_at(finger,pos):
	if active_inputs.has(finger):
		var id=active_inputs[finger]
		if id in SLIDERS:adjust(id,ui.slider_value(id,pos))
		return
	if not drags.has(finger):return
	var d=pos-drags[finger]
	drags[finger]=pos
	var rect=get_viewport().get_visible_rect().size
	if drags.size()>=2 and pinch>0. and mode!="map":
		var span=spread()
		lens.scroll(log(pinch/span)*10.)
		zoom_time=1.4
		pinch=span
	elif mode=="map":
		lens.spin-=d.x*4./minf(rect.x,rect.y)
		lens.tilt=clampf(lens.tilt+d.y*4./rect.y,-1.48,1.48)
	else:lens.motion(d,touch)

func _input(e):
	if booting or photo_busy:return
	if e is InputEventKey:
		if e.echo:return
		if e.keycode==KEY_ALT and mode=="play":
			input_free=e.pressed
			set_mouse()
			return
		if not e.pressed:return
		match e.keycode:
			KEY_ESCAPE,KEY_P:go_back()
			KEY_ENTER,KEY_KP_ENTER:
				if mode=="title":action("start")
				elif mode=="photo":action("snap")
				elif mode!="play":go_back()
			KEY_SPACE:
				if mode=="play":action("horn")
				elif mode=="title":action("start")
			KEY_M:action("map")
			KEY_T:action("time")
			KEY_C:action("view")
			KEY_G:
				if mode=="play":action("miniature")
			KEY_V:action("photo")
			KEY_R:action("rear")
			KEY_F:action("reverse")
			KEY_H,KEY_TAB:
				if mode in ["photo","play"]:action("clean")
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				if mode=="photo":action("pose"+str(e.keycode-KEY_1))
			KEY_F11:action("expand")
			KEY_N:action("music")
			KEY_K:action("resolution")
		return
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A:action("horn" if mode=="play" else "snap" if mode=="photo" else "start" if mode=="title" else "back")
			JOY_BUTTON_B,JOY_BUTTON_START:go_back()
			JOY_BUTTON_Y:action("view")
			JOY_BUTTON_X:action("reverse")
			JOY_BUTTON_BACK:action("map")
		return
	if e is InputEventScreenTouch:
		if not touch:
			touch=true
			ui.touch=true
			Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		if e.pressed:press_at(e.index,e.position)
		else:release_at(e.index,e.position)
	elif e is InputEventScreenDrag:
		drag_at(e.index,e.position)
	elif e is InputEventMouse and e.device!=InputEvent.DEVICE_ID_EMULATION:
		if e is InputEventMouseButton and touch and e.pressed and drags.is_empty() and active_inputs.is_empty():
			touch=false
			ui.touch=false
			if mode=="play":set_mouse()
		if e is InputEventMouseButton:
			if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_MIDDLE]:
				if mode=="pause" and e.pressed:
					var id=ui.hit(e.position)
					if id in ["sense","orbit_sense"]:
						var first=id=="sense"
						var value=lens.sensitivity if first else lens.orbit_sensitivity
						if e.button_index==MOUSE_BUTTON_MIDDLE:
							value=CameraRig.FIRST_DEFAULT if first else CameraRig.ORBIT_DEFAULT
						else:
							value+=.01 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -.01
						adjust(id,CameraRig.sense_position(value))
						save_options()
					return
				if not e.pressed or mode not in ["play","photo"]:return
				if e.button_index==MOUSE_BUTTON_MIDDLE:lens.zoom_default()
				else:lens.scroll(maxf(.15,e.factor)*(-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1))
				zoom_time=1.42
			elif e.button_index==MOUSE_BUTTON_RIGHT and mode=="play" and e.pressed:
				input_free=not input_free
				set_mouse()
			elif e.button_index==MOUSE_BUTTON_LEFT:
				if mode=="play" and not input_free and not touch and not benchmark:
					if e.pressed and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:set_mouse()
				elif e.pressed:press_at(-1,e.position)
				else:release_at(-1,e.position)
		elif e is InputEventMouseMotion:
			if mode=="play" and not touch and not input_free and not benchmark:
				if ignore_next>0: ignore_next-=1
				else:
					var motion=e.screen_relative if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else e.relative
					lens.motion(motion)
					if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and lens.third:
						var p=e.position/get_viewport().get_visible_rect().size
						lens.edge=-signf(p.x-.5)*smoothstep(.89,.995,absf(p.x*2.-1.))*2.1
					else:lens.edge=0.
			else:
				ui.pointer=e.position
				drag_at(-1,e.position)

func keys(first:int,second:int,virtual:String):
	return 1. if Input.is_physical_key_pressed(first) or Input.is_key_pressed(second) or held(virtual) else 0.

func axis(id:int):
	if Input.get_connected_joypads().is_empty():return 0.
	var x=Input.get_joy_axis(Input.get_connected_joypads()[0],id)
	return signf(x)*maxf(0.,absf(x)-.12)/.88

func _physics_process(dt):
	if booting or mode!="play" or benchmark:return
	var throttle=keys(KEY_W,KEY_UP,"throttle")-keys(KEY_S,KEY_DOWN,"reverse_drive")
	var turn=keys(KEY_D,KEY_RIGHT,"right")-keys(KEY_A,KEY_LEFT,"left")
	if not Input.get_connected_joypads().is_empty():
		if absf(throttle)<.01:throttle=clampf(axis(JOY_AXIS_TRIGGER_RIGHT)-axis(JOY_AXIS_TRIGGER_LEFT)-axis(JOY_AXIS_LEFT_Y),-1.,1.)
		if absf(turn)<.01:turn=axis(JOY_AXIS_LEFT_X)
		lens.stick_motion(Vector2(axis(JOY_AXIS_RIGHT_X),axis(JOY_AXIS_RIGHT_Y)),dt)
	drive.step(dt,throttle,turn,Input.is_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_B))

func _process(delta):
	if booting:return
	var dt=minf(delta,.089)
	if mode=="pause" or photo_busy:dt=0.
	elapsed+=dt
	horn_time=maxf(0.,horn_time-dt)
	zoom_time=maxf(0.,zoom_time-dt)
	celebration=maxf(0.,celebration-dt)
	ui.tick(delta)
	render_step(dt)

func render_step(dt:float):
	var scene=mode
	if scene=="pause":scene=previous
	if scene=="time":scene=from_time
	var overview=scene in ["map","finish"]
	var pose=drive.pose(Engine.get_physics_interpolation_fraction() if mode=="play" and not benchmark else 1.)
	var car=Transform3D(pose,pose.y*Geo.R)
	$Tractor.transform=car
	lens.update(elapsed,dt,scene,drive,pose)
	var follow=scene=="play" and lens.third
	tractor.look_around(lens.rider_yaw() if follow else 0.,dt,follow)
	weather.update(elapsed,dt,$Camera,lens.horizon if weather.planetary else lens.sky_frame,overview)
	kit.light(elapsed,weather.light,weather.climate,weather.wind)
	tractor.update(elapsed,drive.steering,drive.speed,drive.odometer,scene=="play" and not lens.third,weather.lamp_power,scene=="play",sin(celebration*PI),weather.local_time(weather.hour),pose.transposed()*weather.wind,scene=="title",dt)
	farm.update(elapsed,dt,car,$Camera,overview,weather)
	window_light.update($Camera,weather,overview)
	farm.marker(elapsed,drive,$Camera,overview,scene in ["map","play"])
	var near=fauna.update(elapsed,dt,drive,overview,lens.follow_distance(),$Camera.global_position)
	field.update(dt,elapsed,car.origin,$Camera,weather,overview,near)
	effects.update(elapsed,dt,scene,lens.horizon,car,weather,$Camera,drive)
	sfx.update(dt,mode,drive,weather,near)

