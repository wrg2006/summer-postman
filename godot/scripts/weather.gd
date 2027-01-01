extends RefCounted
## Sky gradients use the driver's horizon. Celestial directions and local
## lighting come from the same world-space orbit, independent of camera spin.
const CloudField=preload("res://scripts/cloud_field.gd")
const SkyFx=preload("res://shaders/sky.gdshader")
const Regions=preload("res://scripts/regions.gd")
const Geo=preload("res://scripts/globe.gd")
var env=Environment.new()
var dome=ShaderMaterial.new()
var low_fog: FogVolume
var fogbanks: ShaderMaterial
var mist_screen:MeshInstance3D
var mist_ray:ShaderMaterial
var mist_noise:Texture3D
var sun:DirectionalLight3D
var cloud_root=Node3D.new()
var field
var volumes
var layers=[]
var moon:=DirectionalLight3D.new()
var planetary:=true
var sun_dir:=Vector3.UP
var moon_dir:=Vector3.DOWN
var dawn:=0.
var longitude:=0.
# The mail route follows the equator around world X. One full lap
# advances local solar time by 24 hours even with the clock stopped.
const HOUR_ANGLE:=PI/12.
const MOON_AT_22:=Vector3(-.31,.72,-.62)
var weather_drift:=0.
var lightning=preload("res://scripts/lightning.gd").new()
var forward_plus := RenderingServer.get_current_rendering_method()=="forward_plus"
var quality := 2 if forward_plus else 0
var hour := 11.0
var desired := 11.0
enum { CLOUDY, MIST, RAIN, CLEAR }
var forecast := CLOUDY
var regions=Regions.new()
var regional:=true
const CLOUD_FADE_SECONDS := 2.2
var cloud_phase := 1.0
var cloud_cover := 1.0
var rain := 0.0
var mist := 0.0
var night := 0.0
var dusk := 0.0
var light := Vector4(0,1,0,1)
var climate := Vector4.ZERO
var wind := Vector3.RIGHT
var lamp_power := 0.0
var auto_cycle := false

func _init(node:WorldEnvironment, key:DirectionalLight3D):
	sun=key
	moon.name="Moon"
	moon.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.light_color=Color("9bcaff")
	moon.shadow_enabled=false
	moon.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance=44.
	node.add_child(moon)
	sun.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.directional_shadow_blend_splits=true
	key.directional_shadow_split_1=.065
	key.directional_shadow_split_2=.19
	key.directional_shadow_split_3=.46
	key.light_angular_distance=.47 if forward_plus else 0.
	node.environment=env
	dome.shader=SkyFx
	dome.set_shader_parameter("nebula",load("res://assets/sky/milkyway.png"))
	dome.set_shader_parameter("luna",load("res://assets/sky/luna.webp"))
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.radiance_size=Sky.RADIANCE_SIZE_256
	env.sky.process_mode=Sky.PROCESS_MODE_REALTIME
	env.sky.sky_material=dome
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC if forward_plus else Environment.TONE_MAPPER_LINEAR
	env.tonemap_white=3.5
	env.adjustment_enabled=true
	env.ssao_radius=.41
	env.ssao_intensity=2.75
	env.ssao_power=1.31
	env.ssao_detail=.85
	env.ssao_light_affect=.29
	env.ssil_radius=1.82
	env.ssil_intensity=.6
	env.glow_strength=.86
	env.glow_intensity=.48
	env.glow_hdr_threshold=1.28
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_sky_affect=.025
	env.volumetric_fog_sky_affect=.025
	env.volumetric_fog_anisotropy=.51
	env.volumetric_fog_length=49.
	env.volumetric_fog_detail_spread=2.5
	env.volumetric_fog_temporal_reprojection_enabled=true
	env.volumetric_fog_temporal_reprojection_amount=.87
	env.volumetric_fog_ambient_inject=.43
	env.volumetric_fog_albedo=Color(.96,.97,1.)
	cloud_root.name="Cumulus"
	node.add_child(cloud_root)
	if forward_plus:
		fogbanks=ShaderMaterial.new()
		fogbanks.shader=load("res://shaders/ground_fog.gdshader")
		fogbanks.set_shader_parameter("radius",Geo.R)
		low_fog=FogVolume.new()
		low_fog.name="LowMist"
		low_fog.size=Vector3.ONE*130.
		low_fog.material=fogbanks
		node.add_child(low_fog)
	if DisplayServer.get_name()!="headless":
		mist_screen=MeshInstance3D.new()
		mist_screen.name="DepthMist"
		mist_screen.mesh=QuadMesh.new()
		mist_screen.mesh.size=Vector2(2.,2.)
		mist_screen.custom_aabb=AABB(-Vector3.ONE*3000.,Vector3.ONE*6000.)
		mist_screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist_screen.ignore_occlusion_culling=true
		mist_ray=ShaderMaterial.new()
		mist_ray.shader=load("res://shaders/mist_compat.gdshader")
		mist_ray.set_shader_parameter("radius",Geo.R)
		mist_ray.render_priority=12
		mist_screen.material_override=mist_ray
		mist_screen.hide()
		node.add_child(mist_screen)
	field=CloudField.new(cloud_root)
	layers=field.layers
	volumes=preload("res://scripts/cloud_volume.gd").new(node)
	_set_cloud_phase(1.)
	set_quality(quality)

func use_volume()->bool:
	return quality>0 and volumes.available

func set_quality(level:int):
	quality=level
	env.ssao_enabled=forward_plus and level>0
	env.ssil_enabled=forward_plus and level>1
	env.glow_enabled=level>0 if forward_plus else level==2
	sun.directional_shadow_max_distance=[46.,62.,76.][level]
	sun.directional_shadow_split_1=.05 if level==2 else .065
	sun.directional_shadow_split_2=.15 if level==2 else .19
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if level>0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.light_angular_distance=.4 if forward_plus and level==2 else 0.

func local_time(world_hour:float)->float:
	return fposmod(world_hour+longitude,24.) if planetary else world_hour

func set_planetary(enabled:bool):
	if enabled==planetary:return
	# Changing modes keeps the current clock reading, even mid-transition.
	var delta:float=-longitude if enabled else longitude
	hour=fposmod(hour+delta,24.)
	desired=fposmod(desired+delta,24.)
	planetary=enabled

func at_time(h:float,instant:=false):
	desired=fposmod(h-(longitude if planetary else 0.),24.)
	if instant: hour=desired

func night_at(position:Vector3)->float:
	if not planetary:return night
	return 1.-smoothstep(-.54,.014,position.normalized().dot(sun_dir))

func dusk_at(position:Vector3)->float:
	if not planetary:return dusk
	return 1.-smoothstep(.06,.62,absf(position.normalized().dot(sun_dir)))

func window_at(position:Vector3)->float:
	# Switch on at blue hour, well before the last light leaves the fields.
	if not planetary:return night
	return 1.-smoothstep(-.20,.055,position.normalized().dot(sun_dir))

func lamp_at(position:Vector3)->float:
	return clampf(maxf(night_at(position),dusk_at(position)*.36)+rain*.47,0.,1.)

func weather_at(position:Vector3)->Vector4:
	return regions.sample(position) if regional else Regions.TYPES[forecast]

func new_trip():
	lightning.reset()
	regions.generate()
	if regional:
		forecast=CLOUDY
		mist=0.
		rain=0.
		_set_cloud_phase(1.)

func set_weather(index:int,instant:=false):
	regional=false
	forecast=clampi(index,CLOUDY,CLEAR)
	if instant:
		volumes.regional_mix=0.
		_set_cloud_phase(0.0 if forecast==CLEAR else 1.0)
		mist=1.0 if forecast==MIST else 0.0
		rain=1.0 if forecast==RAIN else 0.0

func _set_cloud_phase(phase:float):
	# Keep the phase reversible, even when a second choice interrupts a fade.
	cloud_phase=phase
	cloud_cover=smoothstep(0.,1.,phase)
	RenderingServer.global_shader_parameter_set("cloud_cover",cloud_cover)
	cloud_root.visible=cloud_cover>0.

func update(t:float,dt:float,camera:Camera3D,frame:Basis,overview:bool):
	var weights:Vector4=weather_at(frame.y)
	if regional:
		# The icon names the strongest front. All rendering uses the blend.
		for i in 4:
			if weights[i]>weights[forecast]+.025:forecast=i
	var target_cover:=clampf(1.-weights[CLEAR],0.,1.)
	if dt>0. and cloud_phase!=target_cover:
		_set_cloud_phase(move_toward(cloud_phase,target_cover,dt/CLOUD_FADE_SECONDS))
	if auto_cycle: desired=fposmod(desired+dt*.13,24.)
	var diff=wrapf(desired-hour,-12.,12.)
	hour=fposmod(hour+diff*(1.-exp(-4.2*dt)),24.)
	if absf(diff)<.002: hour=desired
	# Let the storm banks form before the first raindrops arrive.
	var rain_target:=weights[RAIN]*smoothstep(.14,.80,cloud_cover)
	rain=Geo.tween(rain,rain_target,3.04,dt)
	mist=Geo.tween(mist,weights[MIST],3.04,dt)
	# Longitude is needed only for the clock. At the exact poles it is
	# undefined, so keep the last meridian. Lighting never uses atan2.
	if frame.y.y*frame.y.y+frame.y.z*frame.y.z>1e-9:
		longitude=atan2(-frame.y.z,frame.y.y)/HOUR_ANGLE
	var space:=overview and planetary
	var orbit:=Basis(Vector3.RIGHT,(hour-12.)*HOUR_ANGLE)
	var reference:=Basis.IDENTITY if planetary else frame
	sun_dir=reference*orbit.y
	moon_dir=reference*Basis(Vector3.RIGHT,(hour-22.)*HOUR_ANGLE)*MOON_AT_22.normalized()
	var solar:=frame.transposed()*sun_dir
	var lunar:=frame.transposed()*moon_dir
	dawn=smoothstep(-.34,.34,frame.y.dot(reference*orbit.z))
	RenderingServer.global_shader_parameter_set("planet_sun",Vector4(sun_dir.x,sun_dir.y,sun_dir.z,1. if planetary else 0.))
	RenderingServer.global_shader_parameter_set("planet_map",space)
	night=1.-smoothstep(-.54,.014,solar.y)
	dusk=1.-smoothstep(.06,.62,absf(solar.y))
	climate=Vector4(0.,.54,0.,0.) if space else Vector4(rain,night,dusk,mist)
	# Corrections follow the solar elevation. Mist and twilight retain their glow.
	var clear_day=smoothstep(.11,.67,solar.y)*(1.-.36*mist)*(1.-rain)
	if space:clear_day=0.
	env.tonemap_exposure=lerpf(1.07,.904,clear_day) if forward_plus else lerpf(1.,.958,clear_day)
	env.adjustment_contrast=1.022+clear_day*.053 if forward_plus else .982+.016*clear_day
	env.adjustment_saturation=lerpf(1.103,1.16,clear_day) if forward_plus else lerpf(.936,.985,clear_day)
	env.glow_bloom=.045-.031*clear_day
	weather_drift+=dt*(rain*.46-mist*.16)
	# Two directional lights avoid swinging shadows across the ground when
	# sun and moon are on opposite sides of the horizon.
	sun.look_at_from_position(Vector3.ZERO,-sun_dir,reference.x)
	moon.look_at_from_position(Vector3.ZERO,-moon_dir,reference.x)
	var key:=sun_dir.lerp(moon_dir,night)
	light=Vector4(key.x,key.y,key.z,1.-night)
	wind=frame*Vector3(.91,0.,-.3+.2*sin(t*.31))*(.93+.31*rain-.17*mist+.18*sin(t*.93)+.11*sin(2.26*t-.45))
	var warm=dusk*(1.-.473*rain)
	var sunlight=Color("fff0d1").lerp(Color("ff9c55").lerp(Color("ffc7b8"),dawn),warm)
	var attenuation:float=1. if space else (1.-.74*rain)*(1.-.17*mist)
	sun.light_color=Color("fff5e2") if space else sunlight.lerp(Color("fff5e2"),clear_day*.72)
	sun.light_energy=attenuation*(1.35 if space else (1.27+1.01*dusk)*(1.-.056*clear_day)*smoothstep(-.23,.105,solar.y))
	sun.visible=sun.light_energy>.0001
	sun.shadow_enabled=not overview
	sun.light_volumetric_fog_energy=(1.33+.95*dusk)*(1.-.64*mist-.21*rain)
	moon.light_energy=.346*attenuation*(1. if space else smoothstep(-.16,.18,lunar.y)*smoothstep(.0,.55,night))
	moon.visible=moon.light_energy>.0001
	moon.shadow_enabled=not overview and not sun.visible
	lamp_power=lamp_at(frame.y)
	env.ambient_light_color=Color("c2d7f6") if space else Color("e7f5ff").lerp(Color("ffcaaf").lerp(Color("bebef9"),dawn),warm).lerp(Color("8dacf5"),night)
	env.ambient_light_energy=(.34 if space else lerpf(.54,.235,night)*(1.-.15*clear_day))*(1.-.23*climate.x)
	if not forward_plus:
		sun.light_energy*=.389
		moon.light_energy*=.62
		env.ambient_light_energy*=lerpf(1.109,1.57,climate.y)
	var fog_color=Color("c5ddef").lerp(Color("ffc590").lerp(Color("e8cfff"),dawn),warm).lerp(Color("6580bd"),night)
	fog_color=fog_color.lerp(Color("86b9e4"),clear_day*.63)
	_update_fog(camera,overview,t,clear_day,fog_color)
	dome.set_shader_parameter("horizon",frame.transposed())
	# Rotate the star field with the celestial sphere. The moon texture
	# uses a stable tangent in world space, including at the zenith.
	dome.set_shader_parameter("celestial",Basis(Vector3.RIGHT,(22.-hour)*HOUR_ANGLE)*reference.transposed())
	dome.set_shader_parameter("moon_right",frame.transposed()*moon_dir.cross(reference.x).normalized())
	dome.set_shader_parameter("space_view",space)
	dome.set_shader_parameter("dawn",dawn)
	dome.set_shader_parameter("clear_day",clear_day)
	dome.set_shader_parameter("solar",solar)
	dome.set_shader_parameter("lunar",lunar)
	dome.set_shader_parameter("climate",climate)
	dome.set_shader_parameter("seconds",t)
	field.update(self,t,dt,camera,frame,overview,solar,lunar,clear_day)
	volumes.update(self,t,dt,camera,frame,overview)
	# Cold bounce on the land follows the actual cloud pulse. The peak
	# stays in the cloud rather than blowing out the cab at night.
	var pulse=lightning.output.w*rain
	if pulse>0. and not overview:
		env.ambient_light_color=env.ambient_light_color.lerp(Color("d5e8ff"),pulse*.68)
		env.ambient_light_energy+=pulse*(.36+.14*night)*(1. if forward_plus else .77)

func _update_fog(camera:Camera3D,overview:bool,t:float,clear_day:float,fog_color:Color):
	var volume=forward_plus and quality>0 and not overview
	var front=not overview and (mist+rain)>.001
	var soft=Color("99b9c8").lerp(Color("efb78a").lerp(Color("e4bcbe"),dawn),dusk*.65)
	soft=soft.lerp(Color("7796a9"),rain*.85).lerp(Color("415a86"),night)
	var tint=soft.srgb_to_linear()
	var eye=camera.get_camera_transform().origin
	var m:ShaderMaterial
	if forward_plus:
		low_fog.visible=volume and (front or (quality==2 and dusk>.023))
		if low_fog.visible:
			low_fog.global_position=eye
			m=fogbanks
	if mist_screen:
		mist_screen.visible=front and not volume
		if mist_screen.visible:
			m=mist_ray
			m.set_shader_parameter("sun_direction",sun_dir)
			m.set_shader_parameter("steps",[7,10,15][quality])
	if m:
		if not mist_noise:mist_noise=load("res://assets/sky/vapor.res")
		m.set_shader_parameter("eddies",mist_noise)
		m.set_shader_parameter("seconds",t)
		m.set_shader_parameter("climate",climate)
		m.set_shader_parameter("observer",eye)
		m.set_shader_parameter("diffuse",Vector3(tint.r,tint.g,tint.b))
	env.volumetric_fog_enabled=volume
	env.volumetric_fog_length=49.+13.*clampf(mist+rain,0.,1.)
	env.volumetric_fog_sky_affect=.025+.78*mist+.24*rain
	env.volumetric_fog_temporal_reprojection_amount=.87-.18*mist
	env.volumetric_fog_anisotropy=.51-.24*mist
	env.volumetric_fog_density=.0011-.00073*clear_day+.0017*dusk+.0006*mist+.0011*rain
	env.volumetric_fog_emission=fog_color
	env.volumetric_fog_emission_energy=.08*(1.-.81*night)
	# Far-field aerial perspective only. Most visibility loss comes from
	# the nonuniform banks, which do not touch the driver's hands or cab.
	env.fog_enabled=not overview
	env.fog_light_color=fog_color.lerp(soft,.68*(mist+rain))
	env.fog_light_energy=.94-.76*night-.205*clear_day
	env.fog_density=.0029-.00164*clear_day+.0013*mist+.0028*rain
	env.fog_aerial_perspective=.14
	env.fog_sun_scatter=(.165-.102*clear_day)*(1.-.83*mist-.67*rain)
