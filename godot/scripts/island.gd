extends RefCounted
const Geo=preload("res://scripts/globe.gd")
const SOURCE_RADIUS=50.
const S=Geo.R/SOURCE_RADIUS
const AREA_RATIO=(Geo.R/75.)*(Geo.R/75.)
const OBSTACLES={"tree":.36,"mailbox":.15,"hay":.97,"house":3.2,"windmill":1.8,"fence":1.14}

# A Cartesian grid covers the seam and both poles without special cases.
# Cache neighboring cells once so driving only needs a single lookup per step.
static func cell(q:Vector3)->Vector3i:
	return Vector3i((q*(Geo.R/20.)).floor())

static func index_spot(grid:Dictionary,q:Vector3,radius:float):
	var center=cell(q)
	var entry=Vector4(q.x,q.y,q.z,radius/Geo.R)
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				var key=center+Vector3i(x,y,z)
				if not grid.has(key):
					var list:Array[Vector4]=[]
					grid[key]=list
				grid[key].append(entry)

static func available(grid:Dictionary,q:Vector3,radius:float)->bool:
	for p in grid.get(cell(q),[]):
		var gap=p.w+radius/Geo.R
		if q.distance_squared_to(Vector3(p.x,p.y,p.z))<gap*gap:return false
	return true

# Preserve the original courtyard and first delivery at their 75 m world spacing.
static func spread(row,idx:int):
	var d:float=row[idx]
	var x:float=row[idx+1]
	var initial=wrapf(d,-PI*SOURCE_RADIUS,PI*SOURCE_RADIUS)
	var dist=Vector2(initial,x).length()
	var stretch=1.+.5*smoothstep(13.,54.,dist)+(S-1.5)*smoothstep(26.,58.,dist)
	row[idx]=d*S+initial*(stretch-S)
	row[idx+1]=x*stretch

# Offset a cluster in its own tangent frame. Near the poles, adding an offset
# directly to the longitude would collapse a whole flock onto one spot.
static func offset(q:Vector3,x:float,z:float)->Vector3:
	var forward=Geo.north(q)
	return (q*Geo.R+forward.cross(q)*x+forward*z).normalized()

static func add_row(rows:Array,kind:String,q:Vector3,yaw:float,size:float,value:float):
	rows.append([kind,atan2(-q.z,q.y)*Geo.R,asin(clampf(q.x,-1.,1.))*Geo.R,yaw,size,value])

static func expand():
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/layout.json"))
	for row in data.route:spread(row,0)
	for row in data.objects:spread(row,1)
	for row in data.animals:spread(row,1)
	var rng=RandomNumberGenerator.new()
	rng.seed=891724
	var occupied={}
	# Reserve a continuous corridor along each great circle, including the
	# return leg. The first meadow keeps its original cast and skyline.
	index_spot(occupied,Vector3.UP,16.)
	for i in range(1,data.route.size()):
		var a=Geo.spot(data.route[i-1][0],data.route[i-1][1])
		var b=Geo.spot(data.route[i][0],data.route[i][1])
		var steps=ceili(Geo.arc(a,b)/3.)
		for j in steps:index_spot(occupied,a.slerp(b,float(j)/steps),2.7)
	for row in data.objects:
		var r=5. if row[0] in ["house","windmill"] else 2.
		index_spot(occupied,Geo.spot(row[1],row[2]),r*row[4])
	for row in data.animals:index_spot(occupied,Geo.spot(row[1],row[2]),1.25)
	# Jittered Fibonacci sites spread the new orchards and farms by surface
	# area. Unlike latitude strips, the high pastures receive the same density.
	var sites=ceili((408.*AREA_RATIO-data.objects.size())/3.)
	for k in sites:
		var longitude=k*2.399963229728653
		var latitude=asin(1.-2.*(k+.5)/sites)
		var center=Geo.spot(longitude*Geo.R,latitude*Geo.R)
		center=offset(center,rng.randf_range(-5.,5.),rng.randf_range(-5.,5.))
		if center.distance_to(Vector3.UP)*Geo.R<32.:continue
		for j in rng.randi_range(3,6):
			var structure=j==0 and k%5==0
			var q=center if structure else offset(center,rng.randf_range(-7.,7.),rng.randf_range(-7.,7.))
			var size=rng.randf_range(.79,1.32)
			var model=("windmill" if k%2 else "house") if structure else "tree"+str(rng.randi()%5)
			var radius=(4.5 if structure else 1.58)*size
			if not available(occupied,q,radius):continue
			var yaw=rng.randf_range(-PI,PI)
			add_row(data.objects,model,q,yaw,size,4. if structure else 2.15)
			index_spot(occupied,q,radius)
			if model=="house":
				var yard=Geo.north(q).rotated(q,yaw)
				var corner=(q*Geo.R+(-yard*5.4+yard.cross(q)*4.3)*size).normalized()
				if available(occupied,corner,1.6):
					var accessory=["mailbox","laundry","hay"][k/10%3]
					add_row(data.objects,accessory,corner,yaw,size if accessory=="hay" else 1.,1.71)
					index_spot(occupied,corner,2.7 if accessory=="laundry" else 1.6)
		if k%3==1:continue
		var species=["cow","sheep","rabbit"][k/3%3]
		var flock=offset(center,rng.randf_range(-4.,4.),9.)
		for j in 2:
			var p=offset(flock,j*2.85,j*.6)
			if not available(occupied,p,1.23):continue
			add_row(data.animals,species,p,rng.randf_range(-PI,PI),rng.randf_range(.87,1.12),j)
			index_spot(occupied,p,1.23)
	data.walls=[]
	data.wall_cells={}
	for o in data.objects:
		var q=Geo.spot(o[1],o[2])
		var type="tree" if o[0].begins_with("tree") else o[0]
		if type=="laundry":
			var right=Geo.north(q).cross(q).rotated(q,o[3])
			for s in [-1,1]:
				var w=(q*(Geo.R-.035)+right*2.3*s).normalized()
				data.walls.append([w.x,w.y,w.z,.98/Geo.R])
				index_spot(data.wall_cells,w,.98)
		else:
			var radius=OBSTACLES[type]*o[4]+.74
			data.walls.append([q.x,q.y,q.z,radius/Geo.R])
			index_spot(data.wall_cells,q,radius)
	return data
