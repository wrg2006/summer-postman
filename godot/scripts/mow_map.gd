extends RefCounted
## One equirectangular data map is shared by the soil, blades and mower.
## Whole rows near a pole, including the seam, are handled as spherical caps.
const Geo = preload("res://scripts/globe.gd")
## Preserve the original 23 cm equator texel, including on the larger globe.
## The GPU receives only freshly cut tiles, with a texel of overlap for filtering.
const TILE := 512
const ROWS := maxi(1,roundi(PI*Geo.R/(TILE*.23)))
const COLS := ROWS*2
const W := COLS*TILE
const H := W / 2
const STEP := TAU*Geo.R/W
var area := 0.0
var changes := 0
var mask := Image.create_empty(W+2,H+2,false,Image.FORMAT_R8)
var base: Image
var texture := Texture2DArray.new()
var dirty_tiles := {}
var age := 0.0
var cosines := PackedFloat64Array()
var sines := PackedFloat64Array()
var edge := PackedVector2Array()

func _init(layout):
	for row in H:
		var a := ((row+0.5)/H-0.5)*PI
		cosines.append(cos(a))
		sines.append(sin(a))
	for i in 12:
		var x := Geo.DECK*((i+0.5)/6.0-1.0)
		edge.append(Vector2(x,sqrt(Geo.DECK*Geo.DECK-x*x)+0.195))
	for obj in layout.objects:
		# Slender posts stand in grass. Only the mower cuts between them.
		if obj[0] in ["laundry", "fence", "mailbox"]:
			continue
		var is_tree: bool = obj[0].begins_with("tree")
		var radius: float = obj[5]*obj[4]
		var q := Geo.spot(obj[1],obj[2])
		if is_tree:
			stamp(q,0.37*obj[4])
		else:
			stamp(q,radius*0.76)
	for i in range(-34,4):
		stamp(Geo.spot(i*0.1),1.0)
	base=mask.duplicate()
	var tiles:Array[Image]=[]
	for i in ROWS*COLS:tiles.append(tile_image(i))
	var result:=texture.create_from_images(tiles)
	if result!=OK:push_error("Could not create mowing texture: "+error_string(result))
	dirty_tiles.clear()
	area=0.0
	changes=0

func tile_image(i:int)->Image:
	return mask.get_region(Rect2i(i%COLS*TILE,i/COLS*TILE,TILE+2,TILE+2))

func bind(mat:ShaderMaterial):
	mat.set_shader_parameter("cut",texture)
	mat.set_shader_parameter("cut_grid",Vector2(COLS,ROWS))

func reset():
	if changes:
		mask.copy_from(base)
		for i in ROWS*COLS:dirty_tiles[i]=true
	area=0.0
	age=1.0
	changes=0

func stamp(q: Vector3, radius := Geo.DECK) -> float:
	var lon := atan2(-q.z,q.y)
	var lat := asin(clampf(q.x,-1.0,1.0))
	var x0 := (lon/TAU+0.5)*W
	var y0 := (lat/PI+0.5)*H
	var r := radius/STEP
	var d := cos(radius/Geo.R)
	var c := cos(lat)
	var added := 0.0
	for y in range(maxi(0,floori(y0-r)),mini(H,ceili(y0+r))):
		var v := (d-sines[y]*q.x)/maxf(1e-12,cosines[y]*c)
		if v>1.0: continue
		var w := acos(maxf(-1.0,v))*W/TAU
		var a := ceili(x0-w-0.5)
		var b := mini(a+W,floori(x0+w-0.5)+1)
		var num := 0
		for x in range(a,b):
			var col := (x+W)%W
			if mask.get_pixel(col+1,y+1).r<0.5:
				mask.set_pixel(col+1,y+1,Color.WHITE)
				if col==0:mask.set_pixel(W+1,y+1,Color.WHITE)
				elif col==W-1:mask.set_pixel(0,y+1,Color.WHITE)
				num+=1
		if num:
			# Include both sides of tile boundaries, including the longitude seam.
			for ty in range(maxi(0,y-1)/TILE,mini(H-1,y+1)/TILE+1):
				for tx in range(floori(float(a-1)/TILE),floori(float(b)/TILE)+1):
					dirty_tiles[ty*COLS+posmod(tx,COLS)]=true
		added+=num*cosines[y]*STEP*STEP
	if added>0.0:
		area+=added
		changes+=1
	return added

func is_cut(q: Vector3) -> bool:
	var col := floori(W*(0.5+atan2(-q.z,q.y)/TAU))%W
	var row := clampi(floori(H*(0.5+asin(clampf(q.x,-1,1))/PI)),0,H-1)
	return mask.get_pixel((col+W)%W+1,row+1).r>0.5

func load_at(q: Vector3, f: Vector3, sign_z: float) -> float:
	var right := f.cross(q)
	var uncut := 0
	for offset in edge:
		var p := (q*Geo.R+right*offset.x+f*sign_z*offset.y).normalized()
		if not is_cut(p): uncut+=1
	return uncut/12.0

func sync(dt: float, overview: bool):
	age+=dt
	if not dirty_tiles.is_empty() and (overview or age>0.033):
		for i in dirty_tiles:
			texture.update_layer(tile_image(i),i)
		dirty_tiles.clear()
		age=0.0
