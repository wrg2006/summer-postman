extends RefCounted
const Geo=preload("res://scripts/globe.gd")
const BLOCKERS={"tree":2.13,"house":3.44,"windmill":2.42,"hay":1.2}
var props=[]
var crowns=[]
var map_trees=false
var nearby=[]
var last_radial:=Vector3.ZERO
var last_range:=-100.
var lines=[]
var rotors=[]
var chimneys=[]
var houses=[]
var mills=[]
var letter:Node3D
var cottage:Node3D
var halo:MeshInstance3D
var ring:MeshInstance3D
var pulse:MeshInstance3D
var globe_path=Node3D.new()
var pin=Node3D.new()
var gold=StandardMaterial3D.new()
const MAP_SCALE=Geo.R/75.

func _init(parent:Node3D,kit,data):
	for o in data.objects:
		var key=o[0]
		var q=Geo.spot(o[1],o[2])
		var obj=kit.make(key)
		var forward=Geo.north(q).rotated(q,o[3])
		obj.transform=Transform3D(Geo.frame(q,forward).scaled(Vector3.ONE*o[4]),q*(Geo.R-.035))
		obj.visible=false
		parent.add_child(obj)
		var id="tree" if key.begins_with("tree") else key
		props.append([obj,q,BLOCKERS.get(id,0.)*o[4],id in ["house","windmill"]])
		if id=="tree":
			# The detailed and map versions each contain a complete tree.
			var group=obj.find_child("Node2",true,false)
			if group and group.get_child_count()==2:
				crowns.append(group)
				group.get_child(1).hide()
		if id=="windmill":
			mills.append(obj)
			rotors.append(obj.find_child("sails",true,false))
		if id=="house":
			houses.append(obj)
			chimneys.append(obj.find_children("Puff*","MeshInstance3D"))
		if id=="laundry":
			var sheet=obj.find_child("Sheets",true,false)
			lines.append({"root":obj, "shader":sheet.get_surface_override_material(0),
				"side":0.,"x":0.,"push":0.,"velocity":0.,"lift":0.})
	letter=kit.make("letter")
	cottage=kit.make("home")
	parent.add_child(letter)
	parent.add_child(cottage)
	letter.hide()
	cottage.hide()
	gold.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color=Color(1.53,.818,.218)
	gold.cull_mode=BaseMaterial3D.CULL_DISABLED
	ring=make_ring(parent,1.30,.034)
	pulse=make_ring(parent,1.0,.016)
	pulse.material_override=gold.duplicate()
	pulse.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	halo=MeshInstance3D.new()
	var glow=GradientTexture2D.new()
	glow.gradient=Gradient.new()
	glow.gradient.colors=PackedColorArray([Color(1.,.96,.55,.427),Color(1.,.88,.35,.11),Color(1.,.78,.23,0.)])
	glow.gradient.offsets=PackedFloat32Array([0.,.52,1.])
	glow.fill=GradientTexture2D.FILL_RADIAL
	glow.fill_from=Vector2(.5,.5)
	glow.fill_to=Vector2(.5,0.)
	glow.width=128
	glow.height=128
	halo.mesh=QuadMesh.new()
	var light=gold.duplicate()
	light.albedo_texture=glow
	light.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	halo.material_override=light
	halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(halo)
	make_route(parent,data)

func make_ring(parent,radius,width):
	var loop=MeshInstance3D.new()
	var shape=TorusMesh.new()
	shape.inner_radius=radius-width
	shape.outer_radius=radius+width
	shape.rings=54
	shape.ring_segments=5
	loop.mesh=shape
	loop.material_override=gold
	loop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(loop)
	return loop

func make_route(parent,data):
	parent.add_child(globe_path)
	parent.add_child(pin)
	globe_path.name="PostalRoute"
	globe_path.hide()
	pin.hide()
	var dot=SphereMesh.new()
	dot.radius=.35*MAP_SCALE
	dot.height=.70*MAP_SCALE
	dot.radial_segments=9
	dot.rings=5
	var route=data.route
	var markers=[]
	for i in range(1,route.size()):
		var a=Geo.spot(route[i-1][0],route[i-1][1])
		var b=Geo.spot(route[i][0],route[i][1])
		var steps=ceili(Geo.arc(a,b)/(2.23*MAP_SCALE))
		for j in steps:
			var q=a.slerp(b,float(j)/steps).normalized()
			markers.append(Transform3D(Basis.IDENTITY,q*(Geo.R+.367*MAP_SCALE)))
		var loop=make_ring(globe_path,1.64*MAP_SCALE,.245*MAP_SCALE)
		loop.transform=Transform3D(Geo.frame(b,Geo.north(b)),b*(Geo.R+.69*MAP_SCALE))
	var line=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=dot
	mm.instance_count=markers.size()
	for j in markers.size(): mm.set_instance_transform(j,markers[j])
	line.multimesh=mm
	line.material_override=gold
	globe_path.add_child(line)
	var self_dot=MeshInstance3D.new()
	self_dot.mesh=dot
	self_dot.scale=Vector3.ONE*5.
	self_dot.material_override=gold.duplicate()
	self_dot.material_override.albedo_color=Color("fd5938")
	pin.add_child(self_dot)
	make_ring(pin,2.34*MAP_SCALE,.24*MAP_SCALE)

# The skyline moves slowly when driving. Keep a conservative cap around
# the camera and only repeat the planet-wide pass when it approaches the
# cap's edge. Every prop inside still receives the exact per-frame test.
func refresh_cap(radial:Vector3,eye_range:float):
	if absf(eye_range-last_range)<1. and radial.distance_to(last_radial)*Geo.R<6.:return
	last_range=eye_range
	last_radial=radial
	var limit=Geo.skyline(eye_range+1.,14.,12.1)
	nearby.clear()
	for entry in props:
		if entry[1].dot(radial)>limit:nearby.append(entry)
		elif entry[0].visible:entry[0].hide()

func update(t,dt,pose:Transform3D,cam,overview:bool,chase:bool,weather):
	var car=pose.origin
	var up=pose.basis.y
	var at=car+up*1.33
	var arm=cam.global_position-at
	var al=arm.length_squared()
	var eye:Vector3=cam.global_position
	var radial=eye.normalized() if eye.length_squared()>1. else up
	# Cover the tallest windmill, rotating sails and smoke, at any zoom.
	var tower_limit=Geo.skyline(eye.length(),14.,6.)
	var tree_limit=Geo.skyline(eye.length(),9.,4.)
	refresh_cap(radial,eye.length())
	if overview!=map_trees:
		for group in crowns:
			group.get_child(0).visible=not overview
			group.get_child(1).visible=overview
		map_trees=overview
	for entry in nearby:
		var obj=entry[0]
		var q=entry[1]
		var show=q.dot(radial)>(tower_limit if entry[3] else tree_limit)
		if show and chase and entry[2]>0. and al>.5:
			var mid=q*(Geo.R+1.91)-at
			var u=mid.dot(arm)/al
			if u>.045 and (mid-arm*minf(u,1.)).length()<entry[2]: show=false
		if obj.visible!=show: obj.visible=show
	for rotor in rotors:
		if rotor.is_visible_in_tree():
			rotor.rotation.z=.64-t*.283-.094*sin(t*.826)
	for puffs in chimneys:
		if puffs.is_empty() or not puffs[0].is_visible_in_tree(): continue
		var air=puffs[0].global_basis.inverse()*weather.wind
		air=air.normalized()
		for j in puffs.size():
			var puff=puffs[j]
			var a=fposmod(.169*t+j/5.,1.)
			puff.position=Vector3(1.19+a*a*1.82*air.x+.107*sin(10*a+t),5.33+2.67*a,-1.01+a*a*1.82*air.z)
			puff.scale=Vector3(.133+.619*a,.164+.433*a,.131+.563*a)
			puff.rotation.z=.46*t+j
			puff.get_surface_override_material(0).set_shader_parameter("alpha",minf(1.,a*15)*.36*(1.-a))
	for line in lines:
		if not line.root.visible and absf(line.push)<.002:
			line.side=0.
			continue
		var to_local=line.root.global_transform.affine_inverse()
		var local=to_local*car
		if local.length_squared()>32. and absf(line.push)<.002:
			line.side=0.
			continue
		# Sweep four rounded sections: hood, deck, driver and the wider hat.
		# A damped spring keeps the cloth moving after the vehicle has passed.
		var target=0.
		var near=0.
		for z in [-1.09,-.38,.24,.78]:
			var mid=to_local*(pose*Vector3(0,1,z))
			if absf(mid.x)>2.72: continue
			var radius=.92 if z>0 else .78
			near=maxf(near,1.-smoothstep(.14,radius,absf(mid.z)))
		if near>.0:
			if line.side==0: line.side=1. if local.z>0 else -1.
			line.x=Geo.tween(line.x,local.x,24.,dt)
			target=-line.side*near*1.19
		elif absf(local.z)>2.1: line.side=0.
		var n=maxi(1,ceili(dt*120))
		for i in n:
			line.velocity+=((target-line.push)*258.-line.velocity*16.)*(dt/n)
			line.push=clampf(line.push+line.velocity*dt/n,-1.34,1.34)
		line.lift=Geo.tween(line.lift,near,12,dt)
		line.shader.set_shader_parameter("cloth",Vector4(line.x,line.push,line.lift,0))
	globe_path.visible=overview
	pin.visible=overview
	if overview:
		pin.transform=Transform3D(pose.basis,car+up*(2.2*MAP_SCALE))

func marker(t,drive,cam,overview,show):
	var active=show and drive.count<drive.targets.size()
	letter.visible=active and drive.count<5
	cottage.visible=active and drive.count==5
	ring.visible=active and not overview
	pulse.visible=ring.visible
	halo.visible=active
	if not active: return
	var target=drive.targets[drive.count]
	var face=cottage if drive.count==5 else letter
	var far=smoothstep(6,40,drive.distance_left())
	var height=6.*MAP_SCALE if overview else 2.1+5.25*far
	var center=target*(Geo.R+height+.144*sin(t*2.3))
	var size=(6.83*MAP_SCALE if overview else .91+1.62*far)
	var base=cam.global_basis.rotated(cam.global_basis.z,.086*sin(1.76*t))
	face.global_transform=Transform3D(base.scaled(Vector3.ONE*size),center)
	halo.global_transform=Transform3D(base.scaled(Vector3.ONE*size*(3.18+.31*sin(2.3*t))),center-base.z*.22*size)
	if not overview:
		var phase=fposmod(t*.78,1.)
		var b=Geo.frame(target,Geo.north(target))
		ring.transform=Transform3D(b,target*(Geo.R+.311))
		pulse.transform=Transform3D(b.scaled(Vector3.ONE*(1.3+phase*.76)),target*(Geo.R+.29))
		pulse.material_override.albedo_color=Color(1.4,.89,.32,1.-phase)
