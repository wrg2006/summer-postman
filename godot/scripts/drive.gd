extends RefCounted
## Input-independent, fixed-step surface simulation. All velocities are in m/s.
const Geo = preload("res://scripts/globe.gd")
const Island = preload("res://scripts/island.gd")
const Map = preload("res://scripts/mow_map.gd")
const SPEED_GRASS := 4.5
const SPEED_SHORT := 5.6
signal collected(number: int)
signal arrived
var q := Vector3.UP
var f := Vector3.FORWARD
var north := Vector3.FORWARD
var prev := Basis.IDENTITY
var steering := 0.0
var speed := 0.0
var load_level := 0.0
var cut := 0.0
var cut_tail := 0.0
var length_m := 0.0
var odometer := 0.0
var elapsed := 0.0
var count := 0
var guided := true
var track
var wall_cells:Dictionary
var walls: Array[Vector4] = []
var targets := PackedVector3Array()
var impact := 0.0

func _init(data):
	track=Map.new(data)
	wall_cells=data.wall_cells
	for i in range(1,data.route.size()):
		targets.append(Geo.spot(data.route[i][0],data.route[i][1]))
	for row in data.walls:
		walls.append(Vector4(row[0],row[1],row[2],row[3]))

func reset():
	q=Vector3.UP
	f=Vector3.FORWARD
	north=f
	prev=Basis.IDENTITY
	speed=0.0
	load_level=0.0
	steering=0.0
	cut=0.0
	cut_tail=0.0
	length_m=0.0
	odometer=0.0
	elapsed=0.0
	impact=0.0
	count=0
	track.reset()

func bearing() -> float:
	if count>=targets.size(): return 0.0
	var dest := targets[count]
	return atan2(dest.dot(f.cross(q)),dest.dot(f))

func distance_left() -> float:
	return Geo.arc(q,targets[count]) if count<targets.size() else 0.0

func step(dt: float, throttle: float, turn: float, brake: bool):
	prev=Geo.frame(q,f)
	elapsed+=dt
	var direction := signf(speed) if absf(speed)>.03 else signf(throttle)
	var fresh: float = track.load_at(q,f,direction) if direction!=0 else 0.0
	if throttle!=0 and not brake:
		load_level=Geo.tween(load_level,fresh,6.5,dt)
	var cruise := lerpf(2.75,2.2,load_level) if throttle<0 else lerpf(SPEED_SHORT,SPEED_GRASS,load_level)
	var damping := 14.0 if brake else (3.4 if throttle==0 else (6.0 if throttle*speed<0 else 1.92))
	speed=Geo.tween(speed,0.0 if brake else throttle*cruise,damping,dt)
	if absf(speed)<.015: speed=0
	var aim := bearing()
	# Only nudge toward nearby bearings. Manual steering always wins.
	var bias := aim*.93 if guided and absf(turn)<.01 and throttle>0 and absf(aim)<.29 else 0.0
	steering=Geo.tween(steering,turn+bias,9 if turn else 12,dt)
	f=f.rotated(q,-steering*dt*(1.38+.46*(1-absf(speed)/SPEED_SHORT)))
	var before := q
	var arc := speed*dt/Geo.R
	q=(q*cos(arc)+f*sin(arc)).normalized()
	impact=move_toward(impact,0.0,dt*4.0)
	for wall:Vector4 in wall_cells.get(Island.cell(q),[]):
		var w := Vector3(wall.x,wall.y,wall.z)
		if (q-w).length_squared()>=wall.w*wall.w: continue
		var away := (q-w).slide(w).normalized()
		if away.is_zero_approx(): away=-f
		q=(w*cos(wall.w)+away*sin(wall.w)).normalized()
		var into := maxf(0.0,-f.dot(away)*signf(speed))
		impact=maxf(impact,into*absf(speed)/SPEED_SHORT)
		speed*=exp(-dt*(1.1+into*5.0))
	var dx := before.distance_to(q)*Geo.R
	length_m+=dx
	odometer+=dx*signf(speed)
	north=north.slide(q).normalized()
	f=f.slide(q).normalized()
	var removed: float = track.stamp(q) if dx>.0002 else 0.0
	if fresh<=0.0 or dx<=.0002: cut_tail=0.0
	elif removed>.00001: cut_tail=.09
	else: cut_tail=maxf(0.0,cut_tail-dt)
	cut=fresh if cut_tail>0.0 else 0.0
	if count<targets.size() and q.distance_squared_to(targets[count])<pow(2.35/Geo.R,2):
		count+=1
		if count==targets.size(): arrived.emit()
		else: collected.emit(count)

func pose(alpha: float) -> Basis:
	return prev.slerp(Geo.frame(q,f),alpha).orthonormalized()
