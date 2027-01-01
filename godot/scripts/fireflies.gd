extends RefCounted
## A permanent population on the sphere. The active list saves work, but never
## defines where an insect is. Re-entering a patch resumes the same flight.
const Geo=preload("res://scripts/globe.gd")
const Reach=25.
const Refresh=3.
const Cell=Reach+Refresh
const Count=roundi(4.*PI*Geo.R*Geo.R*.158)
var homes=PackedVector3Array()
var cells:Dictionary[Vector3i,Array]={}
var nearby=PackedInt32Array()
var positions=PackedVector3Array()
var last_center=Vector3.INF
var layer=MultiMeshInstance3D.new()
var swarm=MultiMesh.new()

func _init(parent:Node3D):
	var rng=RandomNumberGenerator.new()
	rng.seed=50161
	for i in Count:
		# Uniform surface sampling, with no special tile at a pole or seam.
		var lat=asin(rng.randf_range(-1.,1.))
		var lon=rng.randf_range(-PI,PI)
		var home=Geo.spot(lon*Geo.R,lat*Geo.R)*Geo.R
		homes.append(home)
		var key=Vector3i((home/Cell).floor())
		if not cells.has(key):cells[key]=[]
		cells[key].append(i)
	swarm.transform_format=MultiMesh.TRANSFORM_3D
	swarm.use_custom_data=true
	swarm.mesh=insect()
	swarm.instance_count=512
	swarm.visible_instance_count=0
	swarm.custom_aabb=AABB(-Vector3.ONE*(Geo.R+5.),Vector3.ONE*2.*(Geo.R+5.))
	layer.name="Fireflies"
	layer.multimesh=swarm
	layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.material_override=ShaderMaterial.new()
	layer.material_override.shader=preload("res://shaders/firefly.gdshader")
	layer.visible=false
	parent.add_child(layer)

# UV.x selects halo (0..1), wings (2), luminous abdomen (3) or head (4).
func insect():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		st.set_uv(uv)
		st.add_vertex(Vector3(uv.x-.5,uv.y-.5,0.))
	st.set_uv(Vector2(2.,.5))
	for side in [-1.,1.]:
		st.add_vertex(Vector3(0,.004,-.018))
		st.add_vertex(Vector3(.028*side,.007,-.013))
		st.add_vertex(Vector3(.023*side,.004,.008))
	# Two faceted solids keep their orientation in 3D even when viewed side-on.
	for part in [0,1]:
		st.set_uv(Vector2(3.+part,.5))
		var center=Vector3.ZERO if part==0 else Vector3(0,0,-.017)
		var scale=Vector3(.010,.010,.014) if part==0 else Vector3(.007,.007,.009)
		for k in 6:
			var a=float(k)*TAU/6.
			var b=a+TAU/6.
			for sign_y in [-1.,1.]:
				st.add_vertex(center+scale*Vector3(0,sign_y,0))
				st.add_vertex(center+scale*Vector3(cos(a),0,sin(a)))
				st.add_vertex(center+scale*Vector3(cos(b),0,sin(b)))
	return st.commit()

func gather(car:Vector3):
	nearby.clear()
	last_center=car
	# Cartesian cells bound the work near the patch without special polar cases.
	var center=Vector3i((car/Cell).floor())
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				var key=center+Vector3i(x,y,z)
				if not cells.has(key):continue
				for i in cells[key]:
					if homes[i].distance_squared_to(car)<Cell*Cell:nearby.append(i)
	if nearby.size()>swarm.instance_count:
		swarm.instance_count=nearby.size()+64

func update(t:float,car:Vector3,night:float,rain:float,overview:bool,weather=null):
	var local=weather!=null and weather.planetary
	var dry=1.-smoothstep(.05,.97,rain)
	# Bound the change in solar elevation across the whole patch by its chord.
	# Skip gathering entirely in full daylight, but keep dark meadows in view
	# when the driver is still on the sunny side of the terminator.
	var daylight=car.dot(weather.sun_dir)>Reach if local else night<=.025
	if overview or daylight or dry<=.001:
		layer.visible=false
		swarm.visible_instance_count=0
		positions.clear()
		return
	if last_center.distance_squared_to(car)>=Refresh*Refresh:gather(car)
	positions.resize(nearby.size())
	var used=0
	for i in nearby:
		var anchor=homes[i]
		var d2=anchor.distance_squared_to(car)
		if d2>=Reach*Reach: continue
		var darkness=weather.night_at(anchor) if local else night
		var activity=smoothstep(.025,.82,darkness)*dry
		if activity<=.001:continue
		var up=anchor.normalized()
		var east=Geo.north(up)
		var side=up.cross(east)
		var phase=fmod(i*2.399963,TAU)
		var seed=fmod(i*.75487766,1.)
		var u=t*(.57+.48*seed)+phase
		var v=t*(.89+.32*cos(phase))+phase*2.73
		var dx=.63*sin(u)+.19*sin(2.37*v)
		var dz=.57*cos(v)+.27*sin(.77*u)
		var lift=.83+1.73*seed*seed+.21*sin(1.47*u+phase)+.091*sin(2.21*v)
		var point=anchor+east*dx+side*dz+up*lift
		var away=(point-car).slide(up)
		var alarm=1.-smoothstep(.55,2.35,away.length())
		point+=alarm*(up*1.58+away*.53)
		var heading=east*(.64*cos(u)+.21*cos(2.37*v))-side*.62*sin(v)
		var basis=Geo.frame(up,heading.normalized()) if heading.length_squared()>.0001 else Geo.frame(up,east)
		var pulse=.5+.5*cos(t*(2.25+.91*seed)+phase+.75*sin(.81*v))
		var glow=.058+.942*pow(pulse,2.55)
		var opacity=activity*(1.-smoothstep(17.,Reach,sqrt(d2)))
		positions[used]=point
		swarm.set_instance_transform(used,Transform3D(basis,point))
		swarm.set_instance_custom_data(used,Color(glow,seed,.5+.5*sin(t*64.+phase),opacity))
		used+=1
	positions.resize(used)
	swarm.visible_instance_count=used
	layer.visible=used>0
