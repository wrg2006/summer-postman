extends RefCounted
## Two offscreen passes sample the same planet-relative field: a solar
## transmittance atlas for the land, and a camera ray integral for the sky.
const Geo=preload("res://scripts/globe.gd")
const EXTENT=Geo.R+44.
var available:=false
var view=SubViewport.new()
var shadow=SubViewport.new()
var trace=ShaderMaterial.new()
var project_sun=ShaderMaterial.new()
var composite=ShaderMaterial.new()
var display=MeshInstance3D.new()
var receivers=[]
var generation=-1
var regional_mix=1.
var weather_texture:ImageTexture
var enabled=false
var detail=0
var base:Basis
var last_sun:=Vector3.ZERO
var capture_size:=Vector2i.ZERO

func _init(host:Node):
	var toward=Vector3(.48,.32,-.83).normalized()
	var h=Geo.R+112.
	var from_home=Vector3.UP*Geo.R
	var dot_h=from_home.dot(toward)
	var peak=(from_home+toward*(sqrt(h*h-Geo.R*Geo.R+dot_h*dot_h)-dot_h)).normalized()
	base=Basis(Quaternion(Vector3(0.,1.,1.618034).normalized(),peak)).rotated(peak,2.55)
	# In headless mode there is no viewport texture to bind.
	if DisplayServer.get_name()=="headless":
		display.free()
		view.free()
		shadow.free()
		return
	host.add_child(shadow)
	host.add_child(view)
	shadow.name="SunTransmission"
	view.name="CloudRadiance"
	trace.shader=load("res://shaders/cloud_trace.gdshader")
	project_sun.shader=load("res://shaders/cloud_shadow.gdshader")
	_pass(shadow,project_sun)
	_pass(view,trace)
	trace.set_shader_parameter("shadow_tex",shadow.get_texture())
	display.name="CloudComposite"
	display.mesh=QuadMesh.new()
	display.mesh.size=Vector2(2,2)
	display.custom_aabb=AABB(-Vector3.ONE*5000.,Vector3.ONE*10000.)
	display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.ignore_occlusion_culling=true
	composite.shader=load("res://shaders/cloud_merge.gdshader")
	composite.set_shader_parameter("cloud_image",view.get_texture())
	composite.render_priority=-110
	display.material_override=composite
	display.hide()
	host.add_child(display)
	available=true

func _pass(target:SubViewport,material:ShaderMaterial):
	target.disable_3d=true
	target.transparent_bg=true
	target.gui_disable_input=true
	target.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var quad=ColorRect.new()
	quad.material=material
	target.add_child(quad)
	quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.set_shader_parameter("radius",Geo.R)
	material.set_shader_parameter("extent",EXTENT)

func bind_shadows(kit,meadow):
	if not available:return
	receivers.append(meadow.soil)
	for layer in meadow.clumps:receivers.append(layer.material_override)
	for mat in kit.materials.values()+kit.curtains:
		if mat.shader==kit.STANDARD:receivers.append(mat)
	for mat in receivers:
		mat.set_shader_parameter("cloud_projection",shadow.get_texture())

func _field(regions):
	if regions.generation==generation:return
	generation=regions.generation
	var img=Image.create_empty(96,48,false,Image.FORMAT_RGB8)
	for y in img.get_height():
		var lat=((y+.5)/img.get_height()-.5)*PI
		for x in img.get_width():
			var lon=((x+.5)/img.get_width()-.5)*TAU
			var weights=regions.sample(Geo.spot(lon*Geo.R,lat*Geo.R))
			img.set_pixel(x,y,Color(weights.z,weights.y,weights.w))
	if weather_texture:weather_texture.update(img)
	else:
		weather_texture=ImageTexture.create_from_image(img)
		for mat in [trace,project_sun]:mat.set_shader_parameter("fronts",weather_texture)

func _toggle(active:bool):
	if active==enabled:return
	enabled=active
	display.visible=active
	for vp in [view,shadow]:
		vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	for mat in receivers:mat.set_shader_parameter("volume_shadows",active)

func update(weather,t:float,dt:float,cam:Camera3D,frame:Basis,overview:bool):
	if not available:return
	var map=overview and weather.planetary
	_toggle((map or (weather.use_volume() and not overview)) and (weather.cloud_cover>.0001 or (map and weather.regional)))
	if not enabled:return
	if detail==0:
		for mat in [trace,project_sun]:
			mat.set_shader_parameter("vapor",load("res://assets/sky/vapor.res"))
			mat.set_shader_parameter("castle",load("res://assets/sky/tower_volume.res"))
		detail=1
	_field(weather.regions)
	var level=weather.quality
	var full=weather.forward_plus
	var pixels=Vector2(cam.get_viewport().size)
	var scale=([.28,.43,.64] if full else [.23,.32,.45])[level]
	var budget=1200000. if full else 475000.
	# A 4K photo shares the camera pose and vertical FOV, but the preview
	# can be wider or narrower. Integrate their union, then crop each view.
	if capture_size!=Vector2i.ZERO:
		var aspect=maxf(pixels.aspect(),Vector2(capture_size).aspect())
		pixels=Vector2(aspect,1.)*capture_size.y
		budget=4600000.
		scale=.74 if level==2 else .55
	scale=minf(scale,sqrt(budget/maxf(1.,pixels.x*pixels.y)))
	var dims=Vector2i((pixels*scale).round()).max(Vector2i(2,2))
	if view.size!=dims:view.size=dims
	var side=256 if full and level==2 else 144
	if shadow.size.x!=side:shadow.size=Vector2i(side,side)
	var eye=cam.get_camera_transform()
	var fov=tan(deg_to_rad(cam.fov*.5))
	var travel=t+weather.weather_drift
	var moving=Basis(Vector3(-.12,-1.,.07).normalized(),travel*.0065)*base
	var axis=Vector3.RIGHT if absf(weather.sun_dir.x)<.975 else Vector3.UP
	var u=weather.sun_dir.cross(axis).normalized()
	var sun_frame=Basis(u,weather.sun_dir.cross(u),weather.sun_dir)
	var to_shadow=sun_frame.transposed().scaled(Vector3.ONE*(.5/EXTENT))
	if last_sun!=weather.sun_dir:
		last_sun=weather.sun_dir
		for mat in receivers:mat.set_shader_parameter("to_shadow",to_shadow)
	regional_mix=move_toward(regional_mix,float(weather.regional),dt*.66)
	for mat in [trace,project_sun]:
		mat.set_shader_parameter("orbital",moving.transposed())
		mat.set_shader_parameter("travel",travel)
		mat.set_shader_parameter("sun_frame",sun_frame)
		mat.set_shader_parameter("forecast",Vector4(weather.rain,weather.mist,1.-weather.cloud_cover,regional_mix))
		mat.set_shader_parameter("overview",map)
		mat.set_shader_parameter("home",frame.y)
	trace.set_shader_parameter("eye",eye.origin)
	trace.set_shader_parameter("axes",eye.basis)
	trace.set_shader_parameter("lens",Vector2(fov*pixels.aspect(),fov))
	trace.set_shader_parameter("moon",weather.moon_dir)
	trace.set_shader_parameter("night",weather.night)
	trace.set_shader_parameter("dawn",weather.dawn)
	trace.set_shader_parameter("planetary",weather.planetary)
	trace.set_shader_parameter("samples",([22,38,68] if full else [18,26,38])[level])
	var flash=weather.lightning.output
	var direction=frame*Vector3(flash.x,flash.y,flash.z)
	trace.set_shader_parameter("flash",Vector4(direction.x,direction.y,direction.z,flash.w))
	composite.set_shader_parameter("overview",map)
	composite.set_shader_parameter("sky_aspect",pixels.aspect())
	composite.set_shader_parameter("fade",1. if map else smoothstep(0.,.50,weather.cloud_cover))
