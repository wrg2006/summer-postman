extends RefCounted
## In-cloud discharge. Choose a moving bank once at strike time; orbiting the
## camera during the flash changes its projection, never its position.
var enabled=true
var rng=RandomNumberGenerator.new()
const FIRST=1.65
const SOON=3.5
const LATE=6.5
var cooldown=FIRST
var age=1.
var duration=.72
var direction=Vector3.FORWARD
var strength=1.
var output=Vector4.ZERO
var strikes=0
var path_m=0.
var storm_active=false
var source:MeshInstance3D
var anchor:=Vector3.ZERO

func _init():rng.randomize()

func choose(camera:Camera3D,frame:Basis,banks:Array):
	var eye=camera.get_camera_transform().origin
	var view=camera.global_basis.transposed()*frame
	var screen=camera.get_viewport().get_visible_rect().size
	var half_y=tan(deg_to_rad(camera.fov*.5))
	var half_x=half_y*screen.x/maxf(screen.y,1.)
	var best=-INF
	var previous=direction
	var wanted=rng.randf_range(.28,.64)*(1. if rng.randf()>.5 else -1.)
	# Sample the very same shell centres and metre-sized offsets as the
	# shader, then attach the discharge to that layer for the whole flash.
	for bank in banks:
		var id=bank.id
		var center=frame.transposed()*(bank.layer.global_transform*bank.center-eye)
		var normal=center.normalized()
		if normal.y>.78 or normal.y<-.39:continue
		var right=normal.cross(Vector3.UP).normalized()
		var up=right.cross(normal)
		for j in 5:
			var x=rng.randf_range(-.13,.21) if id=="castle" else rng.randf_range(-.38,.43)
			var y=rng.randf_range(-.37,.48) if id in ["rampart","castle"] else rng.randf_range(-.38,.2)
			var hit=center+bank.width*right*x+bank.height*up*y
			var ray=hit.normalized()
			if ray.y<.028:continue
			var p=view*ray
			if p.z>=-.05:continue
			var offset=Vector2(p.x/half_x,p.y/half_y)/(-p.z)
			var score= -absf(offset.y-.64)*1.5-.65*absf(offset.x-wanted)
			score-=maxf(0.,absf(offset.x)-.84)*3.+maxf(0.,offset.y-.89)*5.
			score+=.26 if id in ["rampart","castle"] else 0.
			score+=rng.randf_range(0.,.17)
			if strikes>0 and ray.dot(previous)>.96:score-=.38
			if score>best:
				best=score
				source=bank.layer
				anchor=source.to_local(eye+frame*hit)
	if best==-INF:return false
	# Measure once, before wind or a moving camera can displace the bank.
	var bank_range=eye.distance_to(source.to_global(anchor))
	age=0.
	duration=rng.randf_range(.63,.86)
	# Place the discharge partway through the rain column. The visible
	# bank marks its far limit. Nearby cells sound sharper and arrive sooner.
	var depth=rng.randf_range(.34,1.)
	path_m=clampf(bank_range*depth,115.,635.)
	strength=rng.randf_range(.89,1.03)*(1.12-.19*depth)
	strikes+=1
	return true

func reset():
	age=1.
	cooldown=FIRST
	output=Vector4.ZERO
	storm_active=false

func step(dt:float,camera:Camera3D,frame:Basis,banks:Array,raining:bool,overview:bool):
	storm_active=enabled and raining and not overview
	if not enabled or not raining:
		reset()
		return
	if overview:
		age=1.
		output=Vector4.ZERO
		return
	if dt<=0.:return
	age+=dt
	cooldown-=dt
	if cooldown<=0.:
		cooldown=rng.randf_range(SOON,LATE) if choose(camera,frame,banks) else 1.5
	var u=age/duration
	if u<1.:
		direction=frame.transposed()*(source.to_global(anchor)-camera.get_camera_transform().origin).normalized()
	# A single soft attack followed by a longer phosphorescent tail.
	var pulse=smoothstep(0.,.102,u)*exp(-4.7*maxf(0.,u-.135))*(1.-smoothstep(.63,1.,u))
	output=Vector4(direction.x,direction.y,direction.z,pulse*strength) if u<1. else Vector4.ZERO
