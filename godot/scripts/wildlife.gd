extends RefCounted
## Radial flock simulation. Only skeletons inside the local meadow are evaluated.
const Geo=preload("res://scripts/globe.gd")
const Island=preload("res://scripts/island.gd")
class Animal:
	var node:MeshInstance3D
	var rig:Node3D
	var coat:int
	var pool:Array
	var skeleton:Skeleton3D
	var species:String
	var cow:bool
	var rabbit:bool
	var size:float
	var seed:float
	var radius:float
	var home:Vector3
	var initial:Vector3
	var q:Vector3
	var forward:Vector3
	var distance:float
	var escape:=Vector3.ZERO
	var speed:=0.
	var stride:=0.
	var alert:=0.
	var delay:=0.
	var flight:=0.
	var wait:=0.
	var clock:=0.
	var pending:=0.
	var calling:=0.
	var body:Vector3
	var joints:Dictionary
	var walls:Array[Vector4]=[]

	func _init(root,row,id,grid:Dictionary,pools:Dictionary):
		species=row[0]
		cow=species=="cow"
		rabbit=species=="rabbit"
		size=row[4]
		seed=id*2.51+row[5]
		home=Geo.spot(row[1],row[2])
		initial=Geo.north(home).rotated(home,row[3])
		radius=(1. if cow else (.34 if rabbit else .61))*size
		for w in grid.get(Island.cell(home),[]):
			if Vector3(w.x,w.y,w.z).distance_to(home)*Geo.R < 13.+w.w*Geo.R: walls.append(w)
		coat=int(row[5])%4
		var key=species+str(coat)
		if not pools.has(key):pools[key]=[]
		pool=pools[key]
		node=MeshInstance3D.new()
		node.lod_bias=.18
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		node.hide()
		reset()

	# Only the animals inside the local horizon need skeletons. Reuse complete
	# imported rigs by species and coat, retaining the animal's own motion state.
	func borrow(kit):
		if pool.is_empty():
			rig=kit.make(species,coat)
			node.add_child(rig)
		else:
			rig=pool.pop_back()
			rig.reparent(node,false)
			rig.show()
		skeleton=rig.find_child("Skeleton3D",true,false)
		if joints.is_empty():
			for i in skeleton.get_bone_count():
				joints[String(skeleton.get_bone_name(i))]=i
			body=skeleton.get_bone_rest(joints.body).origin
		animate()

	func release(stable:Node3D):
		rig.reparent(stable,false)
		pool.append(rig)
		rig=null
		skeleton=null

	func reset():
		q=home
		forward=initial
		speed=0.
		alert=0.
		stride=0.
		delay=0.
		flight=0.
		wait=0.
		clock=0.
		pending=0.
		calling=0.
		pose()
		if skeleton:animate()

	func pose():
		node.transform=Transform3D(Geo.frame(q,forward).scaled(Vector3.ONE*size),q*(Geo.R-.005))

	func rotate_bone(bone,x,y:=0.,z:=0.):
		skeleton.set_bone_pose_rotation(joints[bone],Quaternion.from_euler(Vector3(x,y,z)))

	func animate():
		var a=clock+2.381*seed
		var beat=a*(5.87 if cow else 11.6 if rabbit else 7.1)
		var graze=(1.-maxf(alert,stride*.9))*smoothstep(.12,.84,.63+.53*sin(.73*a+.71))
		var hop=maxf(0.,sin(beat))*stride
		skeleton.set_bone_pose_position(joints.body,body+Vector3.UP*(.143*hop if rabbit else .022*stride*absf(cos(beat))))
		rotate_bone("body",-.167*cos(beat)*stride if rabbit else 0.,0.,.012*sin(a*2.25)+.048*stride*sin(beat))
		var voice=clampf(calling,0.,1.)
		var vibrato=sin(a*(9.8 if cow else 36. if rabbit else 27.))
		var opened=voice*(.87+.13*vibrato)
		var neck=(-1.237 if cow else -.863 if rabbit else -1.207)*graze+.073*alert+.025*sin(2.44*a)+voice*.055
		rotate_bone("neck",neck)
		rotate_bone("head",.297*graze+.058*sin(a*6.25)*graze+.033*sin(2.1*a)+voice*(.105+.014*vibrato),(.191*sin(a*1.316)+.074*sin(.417*a))*(1.-.72*stride),.082*cos(1.83*a)+alert*.135)
		rotate_bone("jaw",-opened*.235)
		skeleton.set_bone_pose_scale(joints.mouth,Vector3.ONE*(.001+.999*opened))
		rotate_bone("tail",(1. if rabbit else .28)*sin(6.4*a)*(.25+stride)-(.095 if cow else 0.),0.,(.62 if cow else .32)*sin(2.3*a+sin(a)*1.84))
		if joints.has("bell"): rotate_bone("bell",-neck*.81+.19*sin(beat*2)*stride)
		var lid=1.-.94*pow(maxf(0.,cos(1.672*a)),284)
		for s in [-1,1]:
			var flick=pow(maxf(0.,sin(3.24*a+s)),12)
			var bend=s*((-.211-.27*graze-.116*sin(beat)*stride) if rabbit else ((.076 if cow else -.292)+.217*alert+.23*flick))
			rotate_bone("ear"+str(s),(.328+.296*stride if rabbit else -.06)+.227*flick+.11*sin(beat+s)*stride,0.,bend+.065*sin(3*a+s))
			skeleton.set_bone_pose_scale(joints["eye"+str(s)],Vector3(1,lid,1))
			for near in [true,false]:
				var k=("fore" if near else "hind")+str(s)
				var gait=beat+(PI if s==1 else 0.)+(0. if near else PI*.785)
				rotate_bone(k,stride*sin(beat)*(-.6 if near else .73) if rabbit else stride*.395*sin(gait))
				rotate_bone(k+"Knee",stride*cos(beat)*.45 if rabbit else stride*maxf(0.,cos(gait))*(-.55 if near else .61))

	func avoid(dt:float,t:float,drive,neighbors):
		var side:Vector3=drive.f.cross(drive.q)
		var along=q.dot(drive.f)*Geo.R
		var lateral=q.dot(side)*Geo.R
		var ahead=along*(-1. if drive.speed<0 else 1.)
		var approaching=absf(drive.speed)>.22 and ahead>-.8 and ahead<5.6+absf(drive.speed)*.55 and absf(lateral)<radius+1.43
		var alarm=flight>0 and delay==0.
		var startled=distance<radius+2.16 or approaching or alarm
		var curious=distance<6.25+radius or wait>0
		var travelled=q.distance_to(home)*Geo.R
		var desired:Vector3
		var pace=0.
		var time=t+seed
		alert=Geo.tween(alert,1. if startled or curious else 0.,4.6,dt)
		if alarm and not approaching and distance>=radius+2.16:
			desired=escape
			pace=3.8 if rabbit else 2.5 if cow else 2.9
		elif startled:
			desired=side*(1 if lateral>0 else -1)+drive.f*clampf(along,-.7,.7)*.41
			pace=3.68 if rabbit else 2.1 if cow else 2.57
		elif wait>0:
			desired=drive.q-q
		elif travelled>1.88 or (not curious and travelled>.74 and sin(.45*time)<-.47):
			desired=home-q
			pace=.84 if rabbit else .64 if cow else .71
		elif curious:
			desired=drive.q-q
		else:
			desired=initial.rotated(q,.79*sin(.39*time)+.29*sin(.134*time))
			if sin(.66*time)>.78: pace=.53 if rabbit else .29 if cow else .34
		desired=desired.slide(q).normalized()
		var angle=forward.signed_angle_to(desired,q)
		var limit=dt*(6.1 if startled else 1.72 if curious else .92)
		forward=forward.rotated(q,clampf(angle,-limit,limit))
		if not startled: pace*=maxf(0.,cos(angle))
		speed=Geo.tween(speed,pace,8. if startled else 4.6,dt)
		stride=Geo.tween(stride,minf(1.,speed*1.85),7.,dt)
		var travel=forward.lerp(desired,.7 if startled else 0.)
		var check=(q+travel*speed*dt/Geo.R).normalized()
		for wall in walls:
			var p=Vector3(wall.x,wall.y,wall.z)
			var gap=wall.w+(radius-.6)/Geo.R
			if check.distance_squared_to(p)<gap*gap:
				check=(p+(check-p).slide(p).normalized()*gap).normalized()
		for b in neighbors:
			if b==self: continue
			var sep=(radius+b.radius)*.95/Geo.R
			if check.distance_squared_to(b.q)<sep*sep:
				check=(b.q+(check-b.q).slide(b.q).normalized()*sep).normalized()
		var safe=(radius+1.15)/Geo.R
		if check.distance_squared_to(drive.q)<safe*safe:
			check=(drive.q+(check-drive.q).slide(drive.q).normalized()*safe).normalized()
		q=check
		forward=forward.slide(q).normalized()
		clock+=dt*(.89+.115*sin(seed)+minf(speed*1.28,1.62))
		pose()
		animate()

var all:Array=[]
var active:Array=[]
var close:Array=[]
var models
var stable=Node3D.new()
var map_mesh={}
var on_map=false
func _init(parent,kit,data,drive):
	models=kit
	# Window lighting registers shared materials before the first visible herd.
	for i in 4:kit.get_finish("Coat",i)
	stable.hide()
	parent.add_child(stable)
	var pools={}
	for row in data.animals:
		var a=Animal.new(parent,row,all.size(),drive.wall_cells,pools)
		all.append(a)
		if not a.rabbit and not map_mesh.has(a.species):
			var sample=kit.make(a.species,a.coat)
			stable.add_child(sample)
			map_mesh[a.species]=sample.find_children("*","MeshInstance3D")[0].mesh
			a.pool.append(sample)

func reset():
	for a in all: a.reset()

func horn(drive):
	var side:Vector3=drive.f.cross(drive.q)
	var sign_z=-1. if drive.speed<-.1 else 1.
	var response=0
	for a in all:
		var distance=a.q.distance_to(drive.q)*Geo.R
		if distance>22.: continue
		var along=a.q.dot(drive.f)*Geo.R
		var lateral=a.q.dot(side)*Geo.R
		var reach=12.+10.*maxf(0.,sign_z*along/maxf(distance,.01))
		if distance>reach: continue
		var ahead=absf(lateral)<4.8 and along*sign_z>0
		var away=signf(lateral) if absf(lateral)>.12 else signf(cos(a.seed))
		a.escape=(side*away*(1. if ahead else absf(lateral)+1.)+drive.f*(.21*sign_z if ahead else along)).slide(a.q).normalized()
		a.delay=.035+.006*distance+.05*(.5+.5*sin(a.seed))
		a.flight=maxf(0.,minf(5.4-a.q.distance_to(a.home)*Geo.R,(3.9 if ahead else 2.6)*(1.-.23*distance/reach)))/(2.5 if a.cow else 3.8 if a.rabbit else 2.9)
		a.wait=2.5+1.25*(1.+sin(a.seed))
		response+=1
	return response

func update(t,dt,drive,overview,zoom,eye:=Vector3.ZERO):
	active.clear()
	close.clear()
	# Visibility follows the camera. Avoidance and sound still follow the driver.
	var radial=eye.normalized() if eye.length_squared()>1. else drive.q
	var limit=Geo.skyline(eye.length(),3.5,3.)
	var reach=maxf(32.,zoom+17.)
	var near_limit=1.-.5*reach*reach/(Geo.R*Geo.R)
	var toggled=overview!=on_map
	on_map=overview
	for a:Animal in all:
		if a.delay>0: a.delay=maxf(0.,a.delay-dt)
		elif a.flight>0: a.flight=maxf(0.,a.flight-dt)
		elif a.wait>0: a.wait=maxf(0.,a.wait-dt)
		var in_sight=a.q.dot(radial)>limit
		if overview:
			# At map scale use the original mesh in its rest pose. Opening
			# the map must not allocate a planet's worth of skeletons.
			if toggled and a.rig:a.rig.hide()
			a.node.visible=not a.rabbit and in_sight
			if a.node.visible and not a.node.mesh:
				a.node.mesh=map_mesh[a.species]
				a.node.material_override=models.get_finish("Coat",a.coat)
			continue
		if toggled and a.node.mesh:a.node.mesh=null
		if not in_sight and not a.rig and not toggled and a.q.dot(drive.q)<near_limit:continue
		a.distance=a.q.distance_to(drive.q)*Geo.R
		var visible=a.distance<reach or in_sight
		if visible!=a.node.visible: a.node.visible=visible
		if visible:
			if not a.rig:a.borrow(models)
			elif toggled:a.rig.show()
			if a.distance<reach:
				a.pending=0.
				active.append(a)
				if a.distance<22.: close.append(a)
			elif dt>0:
				# Distant grazers still breathe and look around. Skip collision
				# searches and stagger their skeleton updates across frames.
				var period=.072+.029*fposmod(a.seed,.99)
				a.pending+=dt
				if a.pending>=period:
					a.clock+=a.pending
					a.pending=0.
					a.animate()
		elif a.rig:a.release(stable)
	for a in active:
		if dt>0: a.avoid(dt,t,drive,active)
	close.sort_custom(func(a,b):return a.distance<b.distance)
	return close
