extends Control
## Vector HUD in a 1280 x 720 design space. Each control registers the same
## rectangle it draws, so touch, pointer and scale changes share hit targets.
const INK=Color("183d37")
const PAPER=Color("fffae9")
const GOLD=Color("ffda64")
const EDGE=Color("e89c31")
const NIGHT=Color("102f33cc")
const GREEN=Color("9cc870")
const MUTED=Color("677b68")
const LIGHT=Color("ffe69a")
const TRACK=Color("dbe0ca")
const FACE=preload("res://assets/ui/summer.ttf")
const TITLE=preload("res://assets/ui/logo.svg")
const Geo=preload("res://scripts/globe.gd")
const Weather=preload("res://scripts/weather.gd")
const SKY_ORDER=[Weather.CLOUDY,Weather.CLEAR,Weather.MIST,Weather.RAIN]
const SKY_NAMES=["多云","薄雾","下雨","晴天"]
const SKY_ICONS=["cloud","mist","rain","sun"]
var game
var refs={}
var styles={}
var hits={}
var pointer=Vector2(-999,-999)
var v=Vector2(1280,720)
var small=false
var touch=false
var unit=1.
var toast=""
var until=0.
var shutter=0.
var feel=0.
var invisible=false
var receding=false
var gradient=GradientTexture2D.new()
var focus="start"
var pressed=""
var hint=""
var timer=0.
var font
var icons={}
var draw_time=0.

func connect_game(owner_node):
	game=owner_node
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if not OS.has_feature("web"):
		font=SystemFont.new()
		font.font_names=PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC"])
		font.font_weight=600
		font.fallbacks=[FACE]
	else:
		font=FACE
		# The canvas has its own scale in portrait. Rasterize at a stable resolution.
		font.oversampling=1.5
	gradient.gradient=Gradient.new()
	gradient.gradient.colors=PackedColorArray([Color("092d34a3"),Color("0a283f52"),Color("0f303100")])
	gradient.gradient.offsets=PackedFloat32Array([0.,.54,1.])
	gradient.width=256
	gradient.height=4
	for id in ["audio","off","music","sun","cloud","clock","expand","rain","mist","moon","map","view","reverse","horn","pause","cross","play","nav","help","mail","grass","home","redo","dir","lens","shutter","check","eye","star","settings"]:
		icons[id]=load("res://assets/ui/"+id+".svg")

func say(text,seconds:=2.25):
	toast=text
	until=seconds
	queue_redraw()

func tick(dt):
	until=maxf(0.,until-dt)
	shutter=maxf(0.,shutter-3.33*dt)
	timer+=dt
	if timer>.025:
		draw_time+=timer
		timer=0.
		queue_redraw()

func hit(pos):
	for id in hits.keys():
		if hits[id].has_point(pos/unit): return id
	return ""

func slider_value(id,pos):
	if not hits.has(id): return 0.
	var r=hits[id]
	return clampf((pos.x/unit-r.position.x)/r.size.x,0.,1.)

func measure():
	var actual=get_viewport_rect().size
	small=actual.aspect()<1.12
	unit=minf(actual.x/650.,actual.y/808.) if small else minf(actual.x/1280.,actual.y/720.)
	v=actual/unit

func shape(rect:Rect2,c:Color,r=18,border=Color.TRANSPARENT,width=0):
	var key=[c,int(r),border,width]
	if not styles.has(key):
		var s=StyleBoxFlat.new()
		s.bg_color=c
		s.set_corner_radius_all(r)
		if width>0:
			s.set_border_width_all(width)
			s.border_color=border
		s.anti_aliasing=true
		s.corner_detail=12
		styles[key]=s
	draw_style_box(styles[key],rect)

func label(string,x,y,size=22,c=PAPER,align=0,type=null):
	var family=type if type else font
	var text=str(string)
	var offset=family.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var w=round(x-offset*(.5 if align==0 else (1 if align>0 else 0)))
	var base=round(y+(family.get_ascent(size)-family.get_descent(size))*.5)
	draw_string(family,Vector2(w,base),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
	return offset

func icon(id,x,y,size=24,color=PAPER,rotation=0.0):
	if rotation!=0.:
		draw_set_transform(Vector2(x,y)*unit,rotation,Vector2.ONE*unit)
		draw_texture_rect(icons[id],Rect2(-size*.5,-size*.5,size,size),false,color)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*unit)
	else:
		draw_texture_rect(icons[id],Rect2(x-size*.5,y-size*.5,size,size),false,color)

func register(id,rect,tip=""):
	hits[id]=rect
	var hot=rect.has_point(pointer/unit) and not touch
	if hot and tip!="": hint=tip
	return hot

func circle(id,symbol,x,y,active=false,tip="",r=24,rot=0.):
	var hot=register(id,Rect2(x-r,y-r,r*2,r*2),tip)
	var level=hot or active or pressed==id
	var color=GOLD if level else NIGHT
	draw_circle(Vector2(x,y+2),r,Color("0e312e38"),true,-1,true)
	draw_circle(Vector2(x,y),r,color,true,-1,true)
	draw_arc(Vector2(x,y),r-.5,0,TAU,56,Color("ffffff4b"),1.25,true)
	icon(symbol,x,y,r*1.02,INK if level else PAPER,rot)

func button(id,title,x,y,w=182,h=54,variant=0,symbol="",size=22):
	var rect=Rect2(x-w*.5,y-h*.5,w,h)
	var hot=register(id,rect)
	var bg=[GOLD,NIGHT,Color("e9ecd8"),INK,Color("fff7dd")][variant]
	var fg=PAPER if variant in [1,3] else INK
	if hot:
		bg=bg.lightened(.105) if variant not in [2,4] else Color("ffe5a4")
	if variant==0:
		shape(Rect2(rect.position+Vector2(0,4),rect.size),EDGE,int(h*.5))
	elif variant==1:
		shape(Rect2(rect.position+Vector2(0,2),rect.size),Color("0d2a2229"),int(h*.5))
	shape(rect,bg,int(h*.5),Color("fffbe851"),1)
	var dx=0.
	if symbol!="":
		var width=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		dx=(size+10)*.5
		icon(symbol,x-.5*width-5,y,size,fg)
	label(title,x+dx,y,size,fg)

func slider(id,x,y,w,value):
	var r=Rect2(x,y-19,w,38)
	register(id,r)
	var tip=x+w*value
	shape(Rect2(x,y-4,w,8),TRACK,4)
	if tip>x+1: shape(Rect2(x,y-4,tip-x,8),Color("4d8970"),4)
	draw_circle(Vector2(tip,y),12,INK,true,-1,true)
	draw_circle(Vector2(tip,y),7.3,GOLD,true,-1,true)

func card(x,y,w,h):
	var r=Rect2(x-w*.5,y-h*.5,w,h)
	shape(r.grow(4),Color("15302c29"),34)
	shape(Rect2(r.position+Vector2(0,6),r.size),Color("12352e41"),31)
	shape(r,PAPER,31,Color("ffffffaf"),2)

func title():
	var x=v.x*.238 if not small else v.x*.5
	var cy=v.y*.387 if not small else v.y*.232
	if not small: draw_texture_rect(gradient,Rect2(0,0,v.x*.65,v.y),false)
	else: draw_rect(Rect2(Vector2.ZERO,v),Color("132d3228"))
	var w=minf(442.,v.x*.366) if not small else minf(400.,v.y*.315)
	var h=w*.5784
	if small: cy=maxf(cy,130.+h*.5)
	var y=cy-h*.5
	var caption_y=y-18
	if small: caption_y=maxf(118.,caption_y)
	draw_line(Vector2(x-132,caption_y),Vector2(x-93,caption_y),PAPER,1.7,true)
	draw_line(Vector2(x+93,caption_y),Vector2(x+132,caption_y),PAPER,1.7,true)
	icon("mail",x-64,caption_y,28,GOLD,-.13)
	label("夏 日 邮 差",x+21,caption_y,23,PAPER)
	draw_texture_rect(TITLE,Rect2(x-w*.5,y+5,w,h),false)
	var bottom=cy+h*.5+109 if not small else v.y-172.
	button("start","开始环游",x,bottom,262,70,0,"play",30)
	button("help","玩法与设置",x,bottom+86,204,51,1,"settings",21)
	if not small:
		label("收集五封信，沿着夏风回家",x,bottom-69,20,PAPER)
	if game.booting: return

func tools():
	var mode=game.mode
	if mode not in ["title","play"]:return
	var ids=["pause","expand","audio","music","time"] if mode=="play" else ["expand","audio","music","time"]
	var tips={"pause":"暂停  Esc","expand":"全屏  F11","audio":"环境与音效","music":"背景音乐","time":"时间和天气  T"}
	var right=v.x-(45 if not small else 39)
	var gap=56 if not small else 63
	if touch and not small:
		right=v.x-68
		gap=76
	for id in ids:
		if small and id=="expand":continue
		var symbol=id
		if id=="audio" and not game.sfx.sound:symbol="off"
		if id=="time":
			symbol=SKY_ICONS[game.weather.forecast]
			if game.weather.forecast==Weather.CLEAR and game.weather.night>.6:symbol="moon"
		circle(id,symbol,right,48,false,tips[id],32 if touch and not small else (24 if not small else 27))
		if id=="music" and not game.sfx.music:
			draw_line(Vector2(right-13,36),Vector2(right+13,60),GOLD,3,true)
		right-=gap

func area_text(value):
	return ("%d 平米" if game.web else "%d m²")%roundi(value)

func status():
	var drive=game.drive
	var x=25.
	shape(Rect2(x,24,235,48),NIGHT,24,Color("ffffff3b"),1)
	icon("mail",x+28,48,24,GOLD)
	label(str(mini(drive.count,5))+" / 5",x+69,48,21)
	draw_line(Vector2(x+104,35),Vector2(x+104,61),Color("ffffff52"),1)
	icon("grass",x+126,48,22,Color("c2e590"))
	label(area_text(drive.track.area),x+178,48,18 if game.web else 19)
	if not small and game.mode=="play" and game.weather.planetary:
		shape(Rect2(x+244,24,118,48),NIGHT,24,Color("ffffff3b"),1)
		icon("moon" if game.weather.night>.5 else "sun",x+269,48,22,LIGHT)
		label(clock(game.weather.local_time(game.weather.hour)),x+318,48,20,PAPER)
	if drive.count<6 and game.mode=="play":
		var y=124. if small else 48.
		var c=125. if touch and small else v.x*.5
		shape(Rect2(c-99,y-24,198,48),NIGHT,24,Color("ffffff36"),1)
		icon("nav",c-70,y,25,GOLD,drive.bearing())
		label("回家" if drive.count==5 else "信件",c-22,y,21)
		label("%d m"%ceili(drive.distance_left()),c+46,y,20,LIGHT)

func dashboard():
	status()
	var y=v.y-51.
	if not touch:
		var x=v.x-48
		for id in ["horn","map","view","photo","reverse"]:
			if id=="reverse" and not game.lens.third:continue
			var tips={"horn":"鸣笛  空格","map":"星球全景  M","view":"切换视角  C","photo":"拍照模式  V","reverse":"切换正反面  F"}
			var active=(id=="horn" and game.horn_time>0.) or (id=="reverse" and cos(game.lens.yaw)<-.996)
			circle(id,"view" if id=="photo" else "lens" if id=="view" else id,x,y,active,tips[id])
			x-=58
		if game.drive.elapsed<8.4 and not small:
			shape(Rect2(24,y-22,464,44),NIGHT,23)
			label("WASD 驾驶    C 跟车    V 拍照    Alt 显示鼠标",256,y,18)
		elif not small:
			var speed=absf(game.drive.speed)*3.6
			shape(Rect2(26,y-22,158,44),NIGHT,21)
			label("%.1f"%speed,79,y,23,GOLD)
			label("km/h",139,y,17)
	else:
		var cy=v.y-64. if small else v.y-85.
		var size=38 if small else 47
		var inset=62. if small else 95.
		var step=95. if small else 116.
		for entry in [["left",inset,cy,-PI/2],["right",inset+step,cy,PI/2],["throttle",v.x-inset,cy-step,0.],["reverse_drive",v.x-inset,cy,PI]]:
			circle(entry[0],"dir",entry[1],entry[2],game.held(entry[0]),"",size,entry[3])
		circle("horn","horn",v.x-inset-step,cy-step*.5,true,"",size)
		var x=v.x-(58. if small else 68.)
		for id in ["map","view","photo","reverse"]:
			if id=="reverse" and not game.lens.third:continue
			circle(id,"view" if id=="photo" else "lens" if id=="view" else id,x,124.,false,"",26. if small else 32.)
			x-=62. if small else 76.
	if game.zoom_time>0. and game.lens.third:
		shape(Rect2(v.x*.5-77,y-22,154,44),NIGHT,22)
		label("%.1f m"%game.lens.follow_distance(),v.x*.5,y,22,LIGHT)

func clock(hour):
	var mins=roundi(hour*60.)%1440
	return "%02d:%02d"%[mins/60,mins%60]

func mouse_slider(id,title,x,y,value):
	label(title,x-222,y,19,INK,-1)
	slider(id,x-64,y,201,game.CameraRig.sense_position(value))
	label("%d%%"%roundi(value*100),x+222,y,21,INK,1)
	if not touch and pressed=="" and hits[id].has_point(pointer/unit):
		hint="鼠标灵敏度    滚轮微调    中键重置"

func menu():
	draw_rect(Rect2(Vector2.ZERO,v),Color("0f252787"))
	var x=v.x*.5
	var width=548.
	var h=648.
	var y=(v.y-h)*.5
	card(x,v.y*.5,width,h)
	var play=game.previous=="play"
	label("歇一会儿" if play else "玩法与设置",x,y+46,36,INK)
	circle("back","cross",x+225,y+46,false,"",19)
	var rows=[["前进  /  倒车","W  S   或   上下键"],["转向  /  刹车","A  D   /   Shift"],["鸣笛让动物避让","空格"],["切换视角  /  环绕","C   /   移动鼠标"],["看正面  /  回到车后","F   /   R"],["缩放  /  默认距离","滚轮   /   中键"],["地图  /  拍照  /  天气","M   /   V   /   T"]]
	if touch:
		rows=[["左手转向，右手前进和倒车",""],["点喇叭，让动物提前让路",""],["单指滑动环视，双指缩放",""],["点取景框切换第一人称和跟车",""],["点人像查看正面和背面",""],["点天气图标切换时间与天气",""],["点相机拍照，点星球看地图",""]]
	for j in rows.size():
		var yy=y+94+j*34
		label(rows[j][0],x-222,yy,20,INK,-1)
		label(rows[j][1],x+222,yy,19,MUTED,1)
		draw_line(Vector2(x-221,yy+16),Vector2(x+221,yy+16),Color("dcdcca"),1)
	mouse_slider("sense","鼠标 · 第一人称",x,y+342,game.lens.sensitivity)
	mouse_slider("orbit_sense","鼠标 · 第三人称",x,y+386,game.lens.orbit_sensitivity)
	label("画面",x-220,y+438,20,INK,-1)
	for j in 3:
		button("quality"+str(j),["流畅","均衡","精致"][j],x-81+j*122,y+438,108,42,3 if j==game.quality else 2,"",19)
	button("guide","转向辅助",x-154,y+492,136,42,2,"check" if game.drive.guided else "",18)
	button("motion","镜头缓动",x-10,y+492,136,42,2,"check" if game.lens.animate else "",18)
	button("miniature","微缩视角" if touch else "微缩视角 G",x+144,y+492,156,42,3 if game.lens.miniature else 2,"check" if game.lens.miniature else "",18)
	button("back2","继续驾驶" if play else "返回首页",x,y+557,438,57,0,"play",24)
	if play:
		button("restart","重新开始",x-112,y+614,182,36,4,"redo",18)
		button("title","回到首页",x+112,y+614,182,36,4,"home",18)
	else: label("沿着黄色指针收齐 5 封信，再回到小屋",x,y+612,18,MUTED)

func time_panel():
	var w=448.
	var x=v.x-w*.5-28. if not small else v.x*.5
	var top=24. if not small else v.y-577.
	var weather=game.weather
	card(x,top+274,w,548)
	label("时间与天气",x-194,top+44,28,INK,-1)
	var flashes=weather.lightning.enabled
	button("lightning","雷电 开" if flashes else "雷电 关",x+88,top+43,112,38,3 if flashes else 2,"",17)
	circle("back","cross",x+180,top+43,false,"",18)
	button("planet","星球昼夜",x-98,top+106,187,44,3 if weather.planetary else 2,"map",18)
	button("fixed","固定时间",x+98,top+106,187,44,2 if weather.planetary else 3,"clock",18)
	top+=66.
	var local=weather.local_time(weather.desired)
	label(clock(local),x-196,top+111,40,INK,-1)
	if weather.planetary:label("当地时间",x-53,top+112,16,MUTED,-1)
	button("cycle","自动流转",x+118,top+107,146,42,3 if weather.auto_cycle else 2,"check" if weather.auto_cycle else "",17)
	slider("hour",x-183,top+160,366,local/24.)
	for i in 4:
		var on=absf(local-[6.,12.,18.,22.][i])<.02
		button("time"+str(i),["日出","正午","傍晚","夜晚"][i],x-148+i*99,top+214,91,44,3 if on else 2,"",19)
	draw_line(Vector2(x-194,top+259),Vector2(x+194,top+259),Color("dadcc3"),1)
	var regions=weather.regional
	button("regions","分区天气",x-110,top+298,166,44,3 if regions else 2,"check" if regions else "map",18)
	label("随位置变化" if regions else "全星球天气一致",x+187,top+298,17,MUTED,1)
	top+=60.
	for i in SKY_ORDER.size():
		var sky=SKY_ORDER[i]
		button("sky"+str(sky),SKY_NAMES[sky],x-148+i*99,top+302,91,49,3 if weather.forecast==sky else 2,SKY_ICONS[sky],18)
	button("back2","完成",x,top+371,382,49,0,"",21)

func photo_mode():
	var c=v.x*.5
	circle("back","cross",52,49,false,"退出拍照  V")
	shape(Rect2(90,26,248,46),NIGHT,23)
	label("夏日邮差   /   拍照模式",214,49,20,PAPER)
	if not game.web and game.lens.forward_plus:
		button("resolution","4K 拍照  K",424,49,146,46,0 if game.ultra_photo else 1,"check" if game.ultra_photo else "",18)
	circle("time","clock",v.x-106,49,false,"时间与天气  T")
	circle("clean","eye",v.x-48,49,false,"隐藏界面  Tab")
	var y=v.y-52
	var width=106. if small else 136.
	for i in 5:
		button("pose"+str(i),["肖像","正面","背影","旅途","整车"][i],c+(i-2)*width,y,width-10,46,1,"",19)
	var x=v.x-171.
	var top=115.
	var n=3 if game.lens.forward_plus else 2
	if small: top=v.y-333.;x=c
	shape(Rect2(x-146,top-21,292,42*n+14),NIGHT,23)
	for i in n:
		var yy=top+5+i*42
		var value=[(game.lens.portrait_height-.45)/1.85,(game.lens.portrait_fov-20.)/50.,game.lens.blur/.86][i]
		label(["高度","视角","景深"][i],x-107,yy,19,PAPER)
		slider(["height","fov","blur"][i],x-64,yy,177,value)
	if not touch and not small:
		shape(Rect2(24,92,244,40),NIGHT,19)
		label("拖动环绕    滚轮缩放",146,112,17,PAPER)
	circle("snap","shutter",x if small else v.x-73,v.y-139 if small else v.y-79,true,"保存照片  Enter",41)

func map_weather():
	var weather=game.weather
	if not weather.regional:return
	var cam=game.lens.cam
	var eye=cam.global_position
	var cells=weather.regions
	for i in cells.centers.size():
		var q=cells.centers[i]
		var facing=q.dot((eye-q*Geo.R).normalized())
		if facing<.28:continue
		var a=smoothstep(.28,.55,facing)
		var pos=cam.unproject_position(q*(Geo.R+3.))/unit
		var kind=cells.kinds[i]
		var name=SKY_ICONS[kind]
		if kind==Weather.CLEAR and weather.night_at(q)>.5:name="moon"
		draw_circle(pos,17,Color(NIGHT,a*.77),true,-1,true)
		icon(name,pos.x,pos.y,21,Color(LIGHT if kind==Weather.CLEAR else PAPER,a))

func finish():
	var drive=game.drive
	var x=v.x*.746 if not small else v.x*.5
	var y=v.y*.5 if not small else v.y*.72
	card(x,y,464,425)
	icon("mail",x,y-150,56,EDGE,-.11)
	label("五封信都到家了",x,y-85,34,INK)
	var values=["%d m"%roundi(drive.length_m),area_text(drive.track.area),"%d:%02d"%[int(drive.elapsed)/60,int(drive.elapsed)%60]]
	for j in 3:
		label(["行驶","割草","用时"][j],x+(j-1)*131,y-20,19,MUTED)
		label(values[j],x+(j-1)*131,y+21,25,INK)
	button("free","继续自由驾驶",x,y+94,343,60,0,"play",23)
	button("restart","再来一圈",x,y+166,221,43,2,"redo",20)

func _draw():
	if not game or game.booting:return
	measure()
	hits.clear()
	hint=""
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*unit)
	if invisible:
		if touch and game.mode=="photo":circle("clean","eye",v.x-51,49)
		return
	match game.mode:
		"title": title()
		"play": dashboard()
		"pause": menu()
		"time": time_panel()
		"map":
			map_weather()
			status()
			button("back","返回驾驶",v.x-128,51,199,54,0,"play")
			shape(Rect2(v.x*.5-172,v.y-77,344,49),NIGHT,24)
			label("拖动星球查看邮路   ·   直径 %d m"%roundi(Geo.R*2.),v.x*.5,v.y-52,19)
		"finish": finish()
		"photo": photo_mode()
	tools()
	if until>0 and game.mode in ["play","photo"]:
		var w=clampf(font.get_string_size(toast,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+66,198.,v.x-16.)
		var cy=200 if small else 113
		shape(Rect2(v.x*.5-w*.5,cy-24,w,48),NIGHT,24)
		label(toast,v.x*.5,cy,21,LIGHT)
	if hint!="":
		var p=pointer/unit
		var width=font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+32
		var x=clampf(p.x,width*.5+9,v.x-width*.5-9)
		var y=p.y+47. if p.y<v.y*.5 else p.y-53.
		shape(Rect2(x-width*.5,y-18,width,36),NIGHT,15)
		label(hint,x,y,17)
	if shutter>0:
		draw_rect(Rect2(Vector2.ZERO,v),Color(1.,1.,.97,shutter*.73))

