extends RefCounted
const Geo=preload("res://scripts/globe.gd")
const Grass=preload("res://shaders/grass.gdshader")
const Soil=preload("res://shaders/soil.gdshader")
# ~5.9 m sectors keep the GPU patch size and culling margins independent of radius.
const RINGS=roundi(PI*Geo.R/5.89)
# Density is in tufts per square metre. Use the mean sector area at the current radius.
const DENSITY_DESKTOP=[82.,34.3,.72,8.4]
const DENSITY_LIGHT=[41.5,21.,.43,5.2]
# Fine blades, field grass, flowers, distant grass. The last band is only
# needed when the camera rises enough to see past the middle band.
const RANGES=[[11.,32.,19.,94.],[13.,40.,24.,101.],[16.,46.,31.,108.]]
var track
var soil=ShaderMaterial.new()
var airglow=MeshInstance3D.new()
var clumps=[]
var centers=PackedVector3Array()
var rects=PackedColorArray()
var row_start=PackedInt32Array()
var row_cos=PackedFloat64Array()
var row_sin=PackedFloat64Array()
var last_fov=0.
var last_aspect=0.
var last_pos:=Vector3(500,0,0)
var last_forward:=Vector3.ZERO
var random=RandomNumberGenerator.new()
var root:Node3D
var level=2
var old_map=true
var browser=OS.has_feature("web")
var meshes={}

func _init(node,record):
	root=node
	track=record
	var patch=load("res://assets/art/patina.png")
	soil.shader=Soil
	soil.set_shader_parameter("clippings",load("res://assets/art/turf.webp"))
	soil.set_shader_parameter("strata",patch)
	track.bind(soil)
	var orb=SphereMesh.new()
	orb.radius=Geo.R-.006
	orb.height=orb.radius*2.
	orb.radial_segments=512
	orb.rings=orb.radial_segments/2
	var terrain=MeshInstance3D.new()
	root.add_child(terrain)
	terrain.name="Field"
	terrain.mesh=orb
	terrain.material_override=soil
	var sky_shell=SphereMesh.new()
	sky_shell.radius=Geo.R+6.
	sky_shell.height=sky_shell.radius*2.
	sky_shell.radial_segments=192
	sky_shell.rings=96
	airglow.name="Atmosphere"
	airglow.mesh=sky_shell
	airglow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	airglow.material_override=ShaderMaterial.new()
	airglow.material_override.shader=preload("res://shaders/atmosphere.gdshader")
	airglow.material_override.set_shader_parameter("solid_radius",Geo.R)
	airglow.material_override.set_shader_parameter("shell_radius",sky_shell.radius)
	airglow.hide()
	root.add_child(airglow)
	for i in RINGS:
		var lat=((i+.5)/RINGS-.5)*PI
		var total=roundi(RINGS*2*cos(lat))
		row_start.append(centers.size())
		row_cos.append(cos(lat))
		row_sin.append(sin(lat))
		for j in total:
			centers.append(Geo.spot(((j+.5)/total-.5)*TAU*Geo.R,lat*Geo.R)*Geo.R)
			rects.append(Color(j,i,total,RINGS))
	row_start.append(centers.size())
	for j in 4:
		var mat=ShaderMaterial.new()
		mat.shader=Grass
		mat.set_shader_parameter("flowers",j==2)
		mat.set_shader_parameter("strata",patch)
		track.bind(mat)
		mat.set_shader_parameter("radius",Geo.R)
		var node3=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.use_colors=true
		if not browser:mm.mesh=tufts(j,false)
		# Capacity for every sector in the largest spherical cap plus a tile margin.
		var chord=RANGES[2][j]+12.
		mm.instance_count=mini(centers.size(),ceili(centers.size()*pow(chord/(2.*Geo.R),2.))+32)
		mm.visible_instance_count=0
		for k in mm.instance_count:
			mm.set_instance_transform(k,Transform3D.IDENTITY)
			mm.set_instance_color(k,Color.WHITE)
		mm.custom_aabb=AABB(Vector3.ONE*(-Geo.R-2.),Vector3.ONE*(Geo.R+2.)*2.)
		node3.multimesh=mm
		node3.name=["FineGrass","FieldGrass","Daisies","DistantGrass"][j]
		node3.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node3.material_override=mat
		root.add_child(node3)
		clumps.append(node3)

func tufts(index:int,light:bool):
	# Identical seeds keep every surviving tuft anchored across quality changes.
	var key=index+(4 if light else 0)
	if not meshes.has(key):
		random.seed=48029+index*78
		meshes[key]=make_tufts(index,DENSITY_LIGHT if light else DENSITY_DESKTOP)
	return meshes[key]

func make_tufts(index,density):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count=roundi(density[index]*4.*PI*Geo.R*Geo.R/centers.size())
	var base=0
	for i in count:
		var uv=Vector2(random.randf(),random.randf())
		st.set_uv2(uv)
		var theta=random.randf()*TAU
		var length=random.randf_range(.245,.54)
		var phase=random.randf()
		if index==2:
			base=flower(st,base,theta,length+.121,phase)
			continue
		for k in (3 if index==0 else 2):
			var a=theta+k*2.38
			var direction=Vector3(sin(a),0.,cos(a))
			var w=Vector3(direction.z,0,-direction.x)*random.randf_range(.009,.022)*(3.35 if index==3 else (1. if index==0 else 1.54))
			var spread=direction*random.randf_range(.063,.212)
			var offset=direction*(.012 if index==0 else .046)
			var tip=Vector3.UP*length*random.randf_range(.69,1.09)
			st.set_normal(direction)
			st.set_color(Color(random.randf(),random.randf(),0.))
			st.set_uv(Vector2(phase,0.))
			st.add_vertex(offset+w)
			st.add_vertex(offset-w)
			if index==0:
				var mid=tip*.59+spread*.35
				st.set_uv(Vector2(phase,.59))
				st.add_vertex(offset+mid+w*.68)
				st.add_vertex(offset+mid-w*.68)
				for h in [0,1,2,2,1,3]: st.add_index(base+h)
				base+=2
			st.set_uv(Vector2(phase,1.))
			st.add_vertex(tip+spread+offset)
			for h in [0,1,2]: st.add_index(base+h)
			base+=3
	return st.commit()

func flower(st,base,angle:float,h:float,z:float):
	var side=Vector3(sin(angle),0.,cos(angle))
	var facet=Vector3(side.z,0.,-side.x)
	var tip=Vector3.UP*h+side*.066
	st.set_color(Color(.16,.41,.056))
	st.set_normal(side)
	st.set_uv(Vector2(z,0.))
	st.add_vertex(facet*.005)
	st.add_vertex(-facet*.005)
	st.set_uv(Vector2(z,1.))
	st.add_vertex(tip)
	for j in [0,1,2]: st.add_index(base+j)
	base+=3
	var palette=[Color(1.,.91,.661),Color(1.,.542,.019),Color(.791,.246,.121),Color(.66,.49,.92)]
	var id=0 if z<.59 else (1 if z<.83 else (2 if z<.94 else 3))
	var size=random.randf_range(.041,.075)
	for j in 8:
		var a=j*TAU/8.+angle
		var dir=side*cos(a)+facet*sin(a)
		var cross_dir=side*sin(a)-facet*cos(a)
		var p=(dir+Vector3.UP*(.1+.698*dir.dot(side)))*size
		st.set_color(palette[id])
		st.add_vertex(tip)
		st.add_vertex(tip+p*.72+cross_dir*size*.293)
		st.add_vertex(tip+p+Vector3.UP*.006)
		st.add_vertex(tip+p*.72-cross_dir*size*.293)
		for k in [0,1,2,0,2,3]: st.add_index(base+k)
		base+=4
		st.set_color(Color(1.,.404,.026) if id!=1 else Color(.55,.14,.019))
		st.add_vertex(tip+Vector3.UP*.016)
		st.add_vertex(tip+p*.35+cross_dir*size*.166)
		st.add_vertex(tip+p*.35-cross_dir*size*.166)
		for k in [0,1,2]: st.add_index(base+k)
		base+=3
	return base

func set_quality(q:int):
	level=q
	if browser:
		for i in clumps.size():clumps[i].multimesh.mesh=tufts(i,q<2)
	last_forward=Vector3.ZERO
	clumps[0].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if q==2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clumps[2].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if q==2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func populate(cam):
	var eye=cam.global_position
	var dir=-cam.global_basis.z
	var size=cam.get_viewport().get_visible_rect().size
	var aspect=size.x/maxf(size.y,1.)
	# Include the corners on wide screens and allow for movement between updates.
	var diagonal=atan(tan(deg_to_rad(cam.fov*.5))*sqrt(1.+aspect*aspect))
	var cut=cos(diagonal+.2)
	if eye.distance_squared_to(last_pos)<.48 and last_forward.dot(dir)>.988 and absf(cam.fov-last_fov)<1. and absf(aspect-last_aspect)<.01: return
	last_fov=cam.fov
	last_aspect=aspect
	last_pos=eye
	last_forward=dir
	var lon=atan2(-eye.z,eye.y)/TAU+.5
	var axis=Vector2(eye.y,eye.z).length()
	var eye2=eye.length_squared()
	var horizon=sqrt(maxf(0.,eye2-Geo.R*Geo.R))+sqrt(2.*Geo.R*.92)
	for k in clumps.size():
		var reach=RANGES[level][k]
		var inner=RANGES[level][1]*.68 if k==3 else 0.
		var node=clumps[k]
		node.material_override.set_shader_parameter("reach",reach)
		node.material_override.set_shader_parameter("inner",inner)
		var mm=node.multimesh
		var used=0
		var cap=minf(reach,horizon)+6.
		# Intersect the visible spherical cap with each latitude in closed form.
		# A longitude interval can wrap the seam or include an entire polar row.
		var projection=(eye2+Geo.R*Geo.R-cap*cap)/(2.*Geo.R)
		for i in RINGS:
			var v=(projection-row_sin[i]*eye.x)/maxf(.000001,row_cos[i]*axis)
			if v>1.:continue
			var count=row_start[i+1]-row_start[i]
			var half_width=acos(maxf(-1.,v))*count/TAU
			var first=ceili(lon*count-half_width-.5)
			var end=mini(first+count,floori(lon*count+half_width-.5)+1)
			for j in range(first,end):
				var id=row_start[i]+(j+count)%count
				var d=centers[id]-eye
				if k==3 and d.length_squared()<(inner-6.)*(inner-6.): continue
				if d.dot(dir)+7.<cut*d.length(): continue
				mm.set_instance_custom_data(used,rects[id])
				used+=1
				if used>=mm.instance_count: break
			if used>=mm.instance_count: break
		mm.visible_instance_count=used

func update(dt:float,t:float,car:Vector3,cam,weather,overview:bool,animals:Array=[]):
	track.sync(dt,overview)
	soil.set_shader_parameter("climate",weather.climate)
	soil.set_shader_parameter("seconds",t)
	soil.set_shader_parameter("mower",car)
	if overview!=old_map or old_map:
		airglow.visible=overview
		if overview:
			airglow.material_override.set_shader_parameter("climate",weather.climate)
			airglow.material_override.set_shader_parameter("sunlight",weather.light)
		for clump in clumps: clump.visible=not overview
		old_map=overview
	if overview: return
	populate(cam)
	for clump in clumps:
		var mat=clump.material_override
		mat.set_shader_parameter("air",weather.wind)
		mat.set_shader_parameter("climate",weather.climate)
		mat.set_shader_parameter("seconds",t)
		mat.set_shader_parameter("mower",car)
		for i in 6:
			var hoof=Vector4(500,500,500,1)
			if i<animals.size():
				var a=animals[i]
				var p=a.q*Geo.R
				hoof=Vector4(p.x,p.y,p.z,1./(a.radius*1.64))
			mat.set_shader_parameter("hoof"+str(i),hoof)
