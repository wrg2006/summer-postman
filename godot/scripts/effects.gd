extends RefCounted
const Air=preload("res://shaders/air.gdshader")
const Geo=preload("res://scripts/globe.gd")
var precipitation
var fireflies
var nodes=[]
var amount=0.
func _init(parent,field):
	precipitation=preload("res://scripts/rain.gd").new(parent,field)
	var r=RandomNumberGenerator.new()
	r.seed=50161
	fireflies=preload("res://scripts/fireflies.gd").new(parent)
	for i in [2,3]:
		var mesh=QuadMesh.new()
		if i==2: mesh.subdivide_width=42
		var mm=MultiMesh.new()
		var mat=ShaderMaterial.new()
		mat.shader=Air
		mat.set_shader_parameter("kind",i)
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=mesh
		mm.instance_count=24 if i==2 else 55
		for j in mm.instance_count:
			mm.set_instance_transform(j,Transform3D.IDENTITY)
			mm.set_instance_custom_data(j,Color(r.randf(),r.randf(),r.randf(),r.randf()))
		var extent=Geo.R+40.
		mm.custom_aabb=AABB(-Vector3.ONE*extent,Vector3.ONE*extent*2.)
		var layer=MultiMeshInstance3D.new()
		layer.name="Breeze" if i==2 else "GrassCuttings"
		layer.multimesh=mm
		layer.material_override=mat
		layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(layer)
		nodes.append(layer)

func update(t,dt,mode,horizon:Basis,pose:Transform3D,weather,cam,drive):
	amount=move_toward(amount,1. if mode=="play" and drive.cut>0 else 0.,dt*6.)
	fireflies.update(t,pose.origin,weather.night,weather.rain,mode in ["map","finish"],weather)
	precipitation.update(t,cam.global_position,weather,mode in ["map","finish"])
	var center=cam.global_position.normalized()*Geo.R
	for i in nodes.size():
		var layer=nodes[i]
		layer.visible=mode not in ["map","finish"] and (i==0 or amount>.001)
		if not layer.visible: continue
		var mat=layer.material_override
		mat.set_shader_parameter("seconds",t)
		mat.set_shader_parameter("climate",weather.climate)
		mat.set_shader_parameter("driving",amount)
		mat.set_shader_parameter("origin",pose.origin if i==1 else center)
		mat.set_shader_parameter("horizon",pose.basis if i==1 else horizon)
