extends RefCounted
## Spherical Voronoi weather patches. No UV poles, wrap seam or random rolls
## during movement. Only starting a new trip changes the weather geography.
const Geo=preload("res://scripts/globe.gd")
const TYPES=[Vector4(1,0,0,0),Vector4(0,1,0,0),Vector4(0,0,1,0),Vector4(0,0,0,1)]
const EDGE=.073
var generation:=0
var centers=PackedVector3Array()
var kinds=PackedInt32Array()
var rng=RandomNumberGenerator.new()

func _init():
	rng.randomize()
	generate()

func generate():
	generation+=1
	centers.clear()
	kinds.clear()
	# Three shuffled sets make every weather reachable on the mail route.
	# The yard itself always starts cloudy.
	var bag=[1,2,3,0,1,2,3,0,1,2,3]
	for i in 12:
		var angle=i*TAU/12.+(rng.randf_range(-.067,.067) if i else 0.)
		var lat=rng.randf_range(-.105,.105) if i else 0.
		var kind=0
		if i>0:
			var slot=rng.randi_range(0,bag.size()-1)
			kind=bag[slot]
			if kind==kinds[i-1]:
				for j in bag.size():
					if bag[j]!=kind:
						slot=j
						break
			kind=bag.pop_at(slot)
		centers.append(Geo.spot(angle*Geo.R,lat*Geo.R))
		kinds.append(kind)
	for side in [-1.,1.]:
		var offset=rng.randf_range(0.,TAU)
		for i in 8:
			var angle=offset+i*TAU/8.+rng.randf_range(-.12,.12)
			centers.append(Geo.spot(angle*Geo.R,side*rng.randf_range(.59,.83)*Geo.R))
			kinds.append(rng.randi_range(0,3))
		centers.append(Vector3.RIGHT*side)
		kinds.append(rng.randi_range(0,3))

func sample(position:Vector3)->Vector4:
	var q=position.normalized()
	var closest=-1.
	for center in centers:closest=maxf(closest,q.dot(center))
	var weights=Vector4.ZERO
	var total=0.
	# Blend by angular proximity to the nearest cell. A typical front spans
	# 50 m, so it takes about eleven seconds to drive between clear plateaus.
	for i in centers.size():
		var gap=closest-q.dot(centers[i])
		if gap>=EDGE:continue
		var weight=1.-smoothstep(0.,EDGE,gap)
		weights+=TYPES[kinds[i]]*weight
		total+=weight
	return weights/total
