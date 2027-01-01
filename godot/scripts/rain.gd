extends RefCounted
## One immutable patch per meadow sector. The camera selects nearby sectors
## only. The shader derives drop IDs from each sector's permanent coordinates.
const Geo=preload("res://scripts/globe.gd")
const RainShader=preload("res://shaders/rain.gdshader")
const STREAMS=[96,176,240]
const IMPACTS=[48,80,112]
const REACH=[21.,26.,31.]
var field
var layers=[]
var patches=[]
var level=-1
var last=Vector3.INF
var tiles=PackedInt32Array()

func _patch(count:int,faces:int):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in count:
		for face in faces:
			# One tangent ring and up to two independent ballistic droplets
			# share the stream ID and the exact landing point.
			st.set_uv2(Vector2(float(j),float(face)))
			for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x-.5,uv.y-.5,0.))
			for i in [0,1,2,0,2,3]:st.add_index(4*(j*faces+face)+i)
	return st.commit()

func _init(parent,meadow):
	field=meadow
	for q in 3:patches.append([_patch(STREAMS[q],1),_patch(IMPACTS[q],2 if q==0 else 3)])
	for splash in [false,true]:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=patches[0][int(splash)]
		# A cap's area is pi times the squared chord. Reserve one
		# additional ring of sectors to accommodate polar rows.
		var cap=31. if splash else 53.
		mm.instance_count=ceili(field.centers.size()*pow(cap/(2.*Geo.R),2.))+16
		mm.visible_instance_count=0
		for i in mm.instance_count:mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.custom_aabb=AABB(-Vector3.ONE*(Geo.R+26.),Vector3.ONE*(Geo.R+26.)*2.)
		var layer=MultiMeshInstance3D.new()
		layer.multimesh=mm
		layer.name="Ripples" if splash else "Rain"
		layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.material_override=ShaderMaterial.new()
		layer.material_override.shader=RainShader
		layer.material_override.set_shader_parameter("splash",splash)
		layer.material_override.set_shader_parameter("radius",Geo.R)
		field.track.bind(layer.material_override)
		layer.visible=false
		parent.add_child(layer)
		layers.append(layer)

func _select(focus:Vector3):
	last=focus
	tiles.clear()
	# A margin around the visible rain covers the sector radius, falling
	# drops blown downwind and the 2 m travelled between tile updates.
	var reach=REACH[level]+15.
	var lon=atan2(-focus.z,focus.y)/TAU+.5
	var axis=Vector2(focus.y,focus.z).length()
	var projection=Geo.R-reach*reach/(2.*Geo.R)
	var impacts=0
	for i in field.row_sin.size():
		var v=(projection-field.row_sin[i]*focus.x)/maxf(.000001,field.row_cos[i]*axis)
		if v>1.:continue
		var count=field.row_start[i+1]-field.row_start[i]
		var half_width=acos(maxf(-1.,v))*count/TAU
		var first=ceili(lon*count-half_width-.5)
		var end=mini(first+count,floori(lon*count+half_width-.5)+1)
		for j in range(first,end):
			var id=field.row_start[i]+(j+count)%count
			layers[0].multimesh.set_instance_custom_data(tiles.size(),field.rects[id])
			tiles.append(id)
			if field.centers[id].distance_squared_to(focus)<25.*25.:
				layers[1].multimesh.set_instance_custom_data(impacts,field.rects[id])
				impacts+=1
	layers[0].multimesh.visible_instance_count=tiles.size()
	layers[1].multimesh.visible_instance_count=impacts

func update(t:float,eye:Vector3,weather,overview:bool):
	var enabled=not overview and weather.rain>.01
	for node in layers:node.visible=enabled
	if not enabled:return
	if level!=weather.quality:
		level=weather.quality
		for i in layers.size():
			layers[i].multimesh.mesh=patches[level][i]
			layers[i].material_override.set_shader_parameter("reach",REACH[level])
		last=Vector3.INF
	var focus=eye.normalized()*Geo.R
	if focus.distance_squared_to(last)>4.:_select(focus)
	for node in layers:
		var mat=node.material_override
		mat.set_shader_parameter("seconds",t)
		mat.set_shader_parameter("climate",weather.climate)
		mat.set_shader_parameter("wind",weather.wind)
		mat.set_shader_parameter("flash",weather.lightning.output.w)
