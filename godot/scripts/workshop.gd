extends RefCounted
## Imported surfaces share one material per finish, including all four animal coats.
const FABRIC = preload("res://shaders/wool.gdshader")
const STANDARD = preload("res://shaders/surface.gdshader")
const GLOW = preload("res://shaders/glow.gdshader")
const FINISH = {"Paint":0,"Textile":1,"Instruments":2,"Indicator":3,"Plaster":4,"Leaves":5,"Coat":6,"Linen":7,"Straw":8,"StrawEnd":8,"Twine":8,"letter":9,"home":9,"Needle":10}
var windows := {}
const GLASS=preload("res://shaders/glass.gdshader")
var scenes := {}
var materials := {}
var curtains := []
var smoke := []

func make(model: String, variant := 0) -> Node3D:
	if not scenes.has(model):
		scenes[model]=load("res://assets/models/"+model+".glb")
	var root: Node3D = scenes[model].instantiate()
	for part in root.find_children("*","MeshInstance3D"):
		if part.name=="litPanes":
			if not windows.has(model):windows[model]=preload("res://scripts/window_light.gd").glass(model)
			part.mesh=windows[model]
			part.set_surface_override_material(0,get_finish("Window",variant))
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		for index in part.mesh.get_surface_count():
			var name=part.mesh.surface_get_material(index).resource_name
			var mat=get_finish(name,variant,model in ["house","windmill"] and name=="Plaster")
			if name=="Yarn":
				part.set_layer_mask_value(2,true)
			if name=="Linen":
				mat=mat.duplicate()
				curtains.append(mat)
			elif name=="Smoke":
				mat=mat.duplicate()
				smoke.append(mat)
				part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.set_surface_override_material(index,mat)
		# Keep thin parts like sails, fence rails and leaf clusters intact.
		part.lod_bias=3.0 if model=="mower" else 2.0
		part.extra_cull_margin=1.6 if model=="laundry" else .35
		if part.name=="Fibre":
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.visibility_range_end=4.0
	return root

func tex(tag: String):
	return load("res://assets/art/"+tag+".png")

func get_finish(tag: String,variant: int,cottage:=false) -> ShaderMaterial:
	var id=tag if tag!="Coat" else "coat"+str(variant%4)
	if cottage:id="Cottage"
	if materials.has(id): return materials[id]
	var mat=ShaderMaterial.new()
	materials[id]=mat
	if tag=="Yarn":
		mat.shader=FABRIC
		mat.set_shader_parameter("stockinette",tex("plain"))
		mat.set_shader_parameter("crochet",tex("crochet"))
		mat.set_shader_parameter("spun",tex("twist"))
	elif tag=="Window":
		mat.shader=GLASS
		mat.set_shader_parameter("rooms",tex("rooms"))
		mat.set_shader_parameter("clouds",load("res://assets/sky/bank.webp"))
		mat.set_shader_parameter("beads",tex("beads"))
	elif tag=="Smoke":
		mat.shader=GLOW
		mat.set_shader_parameter("smoke",tag=="Smoke")
		mat.set_shader_parameter("alpha",0.0)
	else:
		mat.shader=STANDARD
		var kind=FINISH[tag]
		mat.set_shader_parameter("kind",kind)
		if kind<3:
			mat.set_shader_parameter("patina",tex("patina"))
			mat.set_shader_parameter("beads",tex("beads"))
		if kind==8 or kind<3:
			var s="vehicle" if kind<3 else tag
			mat.set_shader_parameter("grain",tex(s+"_n"))
			mat.set_shader_parameter("rough",tex(s+"_r"))
		if kind==2 or (kind>=4 and kind<10):
			mat.set_shader_parameter("paint",tex("Plaster" if cottage else id))
		if cottage:
			mat.set_shader_parameter("facade",true)
			mat.set_shader_parameter("patina",tex("facade"))
			mat.set_shader_parameter("beads",tex("cottage"))
			mat.set_shader_parameter("rough",tex("mill_detail"))
		elif tag=="Coat":
			mat.set_shader_parameter("rough",tex("coat_detail"))
		if tag=="Twine": mat.set_shader_parameter("repeat_x",60.0)
	return mat

func light(t: float, sun: Vector4, weather: Vector4, wind: Vector3):
	for mat in materials.values()+curtains:
		if mat.shader==GLOW: continue
		mat.set_shader_parameter("sun",sun)
		mat.set_shader_parameter("climate",weather)
		if mat.shader in [STANDARD,GLASS]:
			mat.set_shader_parameter("seconds",t)
		if mat.shader==STANDARD:
			mat.set_shader_parameter("air",wind)
