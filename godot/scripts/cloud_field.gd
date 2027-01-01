extends RefCounted
## Cloud centres orbit the planet. Their apparent positions and sizes vary
## with the observer, but their orbits never depend on camera or vehicle axes.
const CloudFx=preload("res://shaders/clouds.gdshader")
const Geo=preload("res://scripts/globe.gd")
const CLOUDS={
"rampart":[.6875,[-46,2,61,.94,.92],[69,10,52,.98,1.14],[160,5,63,.96],[-114,11,49,.94,1.17]],
"castle":[1.333,[21,13,38,1,.89],[103,21,39,.99],[179,7,32,.92,.87],[-71,14,32,1,.91],[45,63,49,.99,.564],[-135,51,46,.95,.55]],
"shred":[.43,[-46,7,33,.48],[4,28,19,.66],[45,40,34,.58],[88,6,49,.65],[138,1,32,.68],[-165,4,32,.76],[-97,-4,42,.76],[-129,40,33,.6],[-34,50,53,.63],[17,77,47,.51],[146,62,44,.69]],
"bank":[.442,[-54,9,36,.87],[-32,0,16,.65],[61,3,33,.72],[125,5,50,.96],[-139,18,37,.93],[-89,36,39,.94],[159,52,34,.84]],
"billow":[.5,[-2,-.5,23,.73],[73,24,32,.85],[157,27,37,.63],[-109,3,30,.83],[-32,35,26,.86]],
"tower":[.667,[38,3,26,.83,.78],[123,22,36,.89,.87],[-146,15,39,.91,1.14],[-76,6,25,.83,.78]],
"moonlit":[.563,[29,1,63,.84],[-85,-2,52,.68],[168,3,70,.85],[55,48,59,.78]],
"fractus":[.563,[-25,14,29,.81],[63,27,38,.71],[-122,24,28,.65],[144,9,35,.8],[-47,70,30,.78]],
"veil":[1.,[14,2,38,.85],[-47,4,34,.91],[68,3,35,.82],[116,2,37,.94],[-124,1,45,.7],[179,0,39,.8],[8,46,42,.65],[127,49,32,.77],[-95,56,40,.83]]
}
const FLOW={"rampart":.0072,"castle":.0088,"shred":.021,"bank":.013,"billow":.016,"tower":.0106,"moonlit":.0074,"fractus":.018,"veil":.002}
# Slot numbers match dev/port/bake_painted.cjs. Towers use a separate
# portrait atlas, with the foreshortened underside reserved for high banks.
const SLOTS={"rampart":0,"shred":1,"bank":2,"billow":3,"tower":4,"fractus":5,"moonlit":6,"veil":7}
var layers=[]
var banks=[]
var axes=[]
var front_rain:=Vector4.ZERO
var front_mist:=Vector4.ZERO
var front_clear:=Vector4.ZERO

func _init(root:Node3D):
	for id in CLOUDS:
		_create_layer(id,root)

func _create_layer(id:String, root:Node3D):
	var obj=MeshInstance3D.new()
	var mat=ShaderMaterial.new()
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var desc=CLOUDS[id]
	# Intersect the original opening view with a finite shell. This keeps
	# the familiar skyline at home and gives nearby banks greater parallax.
	# Scale the angular footprint and layer spacing with the planet. Even
	# the widest bank stays inside the 1 km far plane at full camera zoom.
	var radius=Geo.R*(3.15-layers.size()*.165)
	var start=Vector3.UP*Geo.R
	for index in range(1,desc.size()):
		var args=desc[index]
		var a=deg_to_rad(args[0])
		var h=deg_to_rad(args[1])
		var ray=Vector3(sin(a)*cos(h),sin(h),-cos(a)*cos(h))
		var along=start.dot(ray)
		var distance=sqrt(radius*radius-Geo.R*Geo.R+along*along)-along
		var pivot=start+ray*distance
		var w=distance*tan(deg_to_rad(args[2]*.5))
		var height=w*desc[0]*(args[4] if args.size()>4 else 1.)
		# Stagger the far hemisphere so crossing the equator reveals new banks.
		for copy in 2:
			var center=pivot if copy==0 else -pivot.rotated(Vector3.UP,.39+layers.size()*.57)
			var high=args[1]>=26.
			var az=atan2(center.x,-center.z)
			var slot=(3 if high else (index-1+copy)%3) if id=="castle" else SLOTS[id]
			if id in ["castle","tower","rampart","bank","billow"] and not high:
				banks.append({"layer":obj,"center":center,"width":w,"height":height,"id":id})
			for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(uv)
				st.set_uv2(Vector2(az+PI,1. if high else 0.))
				st.set_color(Color(float(slot)/8.,float((index+copy)%2),0.,args[3]))
				st.set_normal(center.normalized())
				st.add_vertex(Vector3((2.*uv.x-1.)*w,(2.*uv.y-1.)*height,radius))
	mat.shader=CloudFx
	mat.set_shader_parameter("rate",FLOW[id])
	mat.set_shader_parameter("wisps",id in ["shred","fractus","castle"])
	var texture="cumulus" if id=="castle" else "layers"
	mat.set_shader_parameter("atlas",load("res://assets/sky/painted/"+texture+".webp"))
	mat.set_shader_parameter("portrait",id=="castle")
	mat.set_shader_parameter("brush",SLOTS.get(id,-1))
	mat.render_priority=-105+layers.size()
	obj.custom_aabb=AABB(Vector3.ONE*(-radius*1.6),Vector3.ONE*(radius*3.2))
	obj.mesh=st.commit()
	obj.name=id
	obj.material_override=mat
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(obj)
	layers.append(obj)
	axes.append(Vector3(-.32,-.29,-1.).normalized() if id=="shred" else Vector3(-.08,-1.,-.09).normalized())

func _sample_fronts(weather,frame:Basis,dt:float):
	# Four look-ahead samples, shared by the layers. The shader blends
	# them by heading, so turning the camera does not rotate the weather.
	var rain_delta:=Vector4.ZERO
	var mist_delta:=Vector4.ZERO
	var clear_delta:=Vector4.ZERO
	if weather.regional:
		var headings=[frame.x,-frame.x,frame.z,-frame.z]
		var angle=65./Geo.R
		for i in 4:
			var point=frame.y*cos(angle)+headings[i]*sin(angle)
			var front:Vector4=weather.weather_at(point)
			rain_delta[i]=front.z-weather.rain
			mist_delta[i]=front.y-weather.mist
			clear_delta[i]=front.w-(1.-weather.cloud_cover)
	var blend=1.-exp(-dt*3.) if dt>0. else 1.
	front_rain=front_rain.lerp(rain_delta,blend)
	front_mist=front_mist.lerp(mist_delta,blend)
	front_clear=front_clear.lerp(clear_delta,blend)

func update(weather,t:float,dt:float,camera:Camera3D,frame:Basis,overview:bool,solar:Vector3,lunar:Vector3,clear_day:float):
	var travel=t+weather.weather_drift
	for i in layers.size():
		var layer=layers[i]
		layer.visible=not overview
		layer.global_basis=Basis(axes[i],travel*FLOW[layer.name])
	var raining=weather.rain>.45 if weather.regional else weather.forecast==weather.RAIN
	weather.lightning.step(dt,camera,frame,banks,raining,overview)
	if overview or weather.cloud_cover<=0.:return
	_sample_fronts(weather,frame,dt)
	var horizon=frame.transposed()
	var volume=weather.use_volume()
	for layer in layers:
		var mat=layer.material_override
		mat.set_shader_parameter("front_rain",front_rain)
		mat.set_shader_parameter("front_mist",front_mist)
		mat.set_shader_parameter("front_clear",front_clear)
		mat.set_shader_parameter("horizon",horizon)
		mat.set_shader_parameter("volume_active",volume)
		mat.set_shader_parameter("travel",travel)
		mat.set_shader_parameter("discharge",weather.lightning.output)
		mat.set_shader_parameter("clear_day",clear_day)
		mat.set_shader_parameter("solar",solar)
		mat.set_shader_parameter("lunar",lunar)
		mat.set_shader_parameter("climate",weather.climate)
		mat.set_shader_parameter("dawn",weather.dawn)
		mat.set_shader_parameter("seconds",t)
