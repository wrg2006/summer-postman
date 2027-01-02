extends RefCounted
## Build the glass at the authored recesses. UVs survive mesh simplification,
## unlike the old alpha rings, which collapsed into spikes at a distance.
var houses=[]
var receivers=[]
var active=[]
var lamps=[]
var mills=[]
var mill_lamps=[]
var active_mill:Node3D
var mill_gain=0.
var last_gains=Vector3.INF

static func pane(st:SurfaceTool,yaw:float,x:float,y:float,z:float,width:float,height:float,kind=0,tilt:=0.,room:=0):
	var basis=Basis(Vector3.UP,yaw)
	st.set_normal(basis*Vector3(0,-sin(tilt),cos(tilt)))
	st.set_color(Color(width*.5,height*.5,0.,1.))
	st.set_uv2(Vector2(kind,room))
	for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		st.set_uv(uv)
		var dy=(uv.y-.5)*height*1.74
		st.add_vertex(basis*Vector3(x+(uv.x-.5)*width*1.74,y+dy*cos(tilt),z+dy*sin(tilt)))

static func glass(model:String):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if model=="house":
		for i in 4:
			var yaw=i*PI*.5
			var spacing=1.683 if i==0 else (1.765 if i==2 else .901)
			for side in [-1.,1.]:
				pane(st,yaw,spacing*side,1.64,2.088 if i%2==0 else 3.043,.908,1.12,0,0.,(i+int(side>0.))%2)
			if i%2==0:pane(st,yaw,0,3.57,2.045,.69,.69,1)
		pane(st,PI,0,1.64,2.088,.908,1.12)
		pane(st,0,0,1.898,2.182,.613,.708,3,0.,1)
		# The cottage's curved milk-glass shade now emits directly behind its guards.
	else:
		for i in 5:
			var yaw=i*TAU/5.
			pane(st,yaw,0,4.126,1.318,.465,.669,4,0.,2)
			if i:pane(st,yaw,0,1.58,1.576,.474,.878,5,-.11,2)
	return st.commit()

func _init(farm,kit,field):
	houses=farm.houses
	mills=farm.mills
	receivers.append(field.soil)
	for clump in field.clumps:receivers.append(clump.material_override)
	for mat in kit.materials.values()+kit.curtains:
		if mat.shader in [kit.STANDARD,kit.FABRIC]:receivers.append(mat)
	for house in houses:
		# Low intensity local bounce also lights nearby objects and volumetric fog.
		var light=OmniLight3D.new()
		light.name="PorchLamp"
		light.position=Vector3(.46,2.09,2.71)
		light.light_color=Color("ffb460")
		light.omni_range=3.84
		light.omni_attenuation=1.36
		light.light_volumetric_fog_energy=.81
		light.light_specular=.24
		light.visible=false
		house.add_child(light)
		lamps.append(light)
	# The four lower openings share a pool of lights between distant mills.
	# Upper windows light their narrow balcony directly in the surface shader.
	for i in range(1,5):
		var light=OmniLight3D.new()
		light.name="MillWindow"+str(i)
		light.light_color=Color("ffb460")
		light.omni_attenuation=1.36
		light.light_volumetric_fog_energy=.72
		light.light_specular=.21
		light.visible=false
		mills[0].get_parent().add_child(light)
		mill_lamps.append(light)

func update_mill(eye:Vector3,weather,overview:bool):
	var closest:Node3D
	var distance=48.
	var level=0.
	if not overview:
		for tower in mills:
			var d=eye.distance_to(tower.global_position)
			if tower.visible and d<distance:
				var tower_gain=weather.window_at(tower.global_position)
				if tower_gain<=.001:continue
				level=tower_gain
				distance=d
				closest=tower
	if closest!=active_mill:
		active_mill=closest
		if closest:
			var inv=closest.global_transform.affine_inverse()
			for mat in receivers:mat.set_shader_parameter("mill_room",inv)
			for i in mill_lamps.size():
				var light=mill_lamps[i]
				var local=Vector3(0,1.65,2.15).rotated(Vector3.UP,(i+1)*TAU/5.)
				light.global_position=closest.to_global(local)
				light.omni_range=2.65*closest.global_basis.y.length()
	var gain=level*(1.-smoothstep(28.,48.,distance))
	if gain!=mill_gain:
		for mat in receivers:mat.set_shader_parameter("mill_energy",gain)
		mill_gain=gain
	var bounce=level*(1.-smoothstep(24.,42.,distance))
	for light in mill_lamps:
		light.visible=bounce>.001
		if light.visible:light.light_energy=bounce*(.87 if weather.forward_plus else .58)

func update(cam,weather,overview:bool):
	# A distant porch can already be in shadow at the driver's sunset.
	# Select only lit buildings for the limited spill-light slots.
	var eye=cam.global_position
	update_mill(eye,weather,overview)
	var nearest=[]
	var distances=[]
	var levels=[]
	for i in houses.size():
		var house=houses[i]
		var d=eye.distance_to(house.global_position)
		var gain=weather.window_at(house.global_position) if not overview and house.visible and d<48. else 0.
		var k=gain*(1.-smoothstep(24.,42.,d))
		lamps[i].visible=k>.001
		if k>0.:lamps[i].light_energy=k*(2.15 if weather.forward_plus else 1.65)
		if gain<=.001:continue
		var slot=distances.bsearch(d)
		distances.insert(slot,d)
		nearest.insert(slot,i)
		levels.insert(slot,gain*(1.-smoothstep(28.,48.,d)))
	var fade=Vector3.ZERO
	if nearest.size()>3:nearest.resize(3)
	for i in nearest.size():
		fade[i]=levels[i]
	if active!=nearest:
		active=nearest
		for i in active.size():
			var inv=houses[active[i]].global_transform.affine_inverse()
			for mat in receivers:mat.set_shader_parameter("room"+str(i),inv)
	if fade!=last_gains:
		for mat in receivers:mat.set_shader_parameter("room_energy",fade)
		last_gains=fade
