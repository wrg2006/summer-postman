extends RefCounted
const OGG=["rain","engine","air","blade","bird","pickup","welcome"]
const THUNDER=["thunder_near","thunder_mid","thunder_far"]
const LOOP=["engine","air","blade","rain","summer"]
const VOICES={"cow":["cow","calf"],"sheep":["sheep","lamb","lambshort"],"rabbit":["sniff","rabbit"]}
var clips:Dictionary={}
var players:Dictionary={}
var talking:AudioStreamPlayer3D
var current
var sound=true
var music=true
var heard_strike=0
var pending_thunder=-1.
var last_peal=-1
var thunder_count=0
var thunder_rng=RandomNumberGenerator.new()
var motion=false
var countdown=1.5
var birds=4.0
var last={}
var blade=0.0
var started=false
var rng=RandomNumberGenerator.new()

func _init(parent):
	rng.seed=77811
	thunder_rng.randomize()
	for id in OGG+THUNDER+["summer","horn","cow","calf","lamb","lambshort","sheep","sniff","rabbit"]:
		var stream=load("res://assets/sounds/"+id+(".ogg" if id in OGG else ".mp3"))
		clips[id]=stream
		var player=AudioStreamPlayer.new()
		if id in LOOP:
			stream.loop=true
			player.volume_db=-80
		player.stream=stream
		player.name="Audio_"+id
		parent.add_child(player)
		players[id]=player
	talking=AudioStreamPlayer3D.new()
	talking.name="NearbyAnimal"
	talking.unit_size=4.5
	talking.max_distance=22.
	talking.max_db=-7.
	talking.panning_strength=1.24
	parent.add_child(talking)

func shutdown():
	stop_calls()
	for player in players.values():
		player.stream_paused=false
		player.stop()

func play(id:String,volume:float):
	if not sound: return
	var p=players[id]
	p.volume_db=linear_to_db(volume)
	p.play()

func stop_calls():
	talking.stop()
	if current: current.calling=0.
	current=null

func horn():
	stop_calls()
	countdown=2.4
	play("horn",.52)

func set_gain(id:String,amp:float):
	var p=players[id]
	var active=amp>.0001
	if active:
		p.volume_db=linear_to_db(amp)
		if not p.playing and not p.stream_paused: p.play()
		p.stream_paused=false
	elif p.playing and not p.stream_paused:
		p.volume_db=-80
		p.stream_paused=true

func voice(near,night,dt,speed):
	countdown-=dt
	if current:
		if not talking.playing or not near.has(current):
			stop_calls()
		else:
			var t=talking.get_playback_position()
			var len=talking.stream.get_length()
			current.calling=smoothstep(0.,.09,t)*(1.-smoothstep(len*.73,len,t))*(.77+.22*cos(13.*t))
			talking.global_position=current.node.position+current.q*current.radius
	if countdown<=0. and current==null:
		var pick=null
		var rank=-100.
		for a in near:
			if a.distance>(5.8 if a.rabbit else 17.8): continue
			var score=rng.randf_range(0.,6.)-a.distance-(9. if last.has(a) else 0.)-a.alert*.5
			if score>rank:
				pick=a
				rank=score
		if not pick:
			countdown=.82
			return
		if last.size()>=3: last.erase(last.keys()[0])
		last[pick]=true
		var options=VOICES[pick.species]
		var id=options[rng.randi()%options.size()]
		talking.stream=clips[id]
		talking.global_position=pick.node.position+pick.q*pick.radius
		talking.volume_db=-8.-night*5.7-absf(speed)*.36-(4. if pick.rabbit else 0.)
		talking.pitch_scale=clampf(1.04-.22*(pick.size-1.)+rng.randf_range(-.067,.053),.89,1.21)
		talking.play()
		current=pick
		countdown=rng.randf_range(3.39,6.57)+3.7*night

func clear_thunder():
	pending_thunder=-1.
	for name in THUNDER:
		var player=players[name]
		if player.stream_paused or player.playing:
			player.stream_paused=false
			player.stop()

func storm(dt:float,mode:String,weather):
	var bolt=weather.lightning
	if not sound or not bolt.storm_active or mode in ["title","map","finish"]:
		heard_strike=bolt.strikes
		clear_thunder()
		return
	var frozen=mode=="pause"
	for name in THUNDER:
		var player=players[name]
		if player.stream_paused!=frozen and (player.stream_paused or player.playing):player.stream_paused=frozen
	if frozen:return
	if heard_strike!=bolt.strikes:
		heard_strike=bolt.strikes
		pending_thunder=bolt.path_m/343.
	elif pending_thunder>=0.:
		pending_thunder-=dt
		if pending_thunder<=0.:
			pending_thunder=-1.
			var far=smoothstep(195.,497.,bolt.path_m)
			var tone=clampi(roundi(2.*far+thunder_rng.randf_range(-.70,.70)),0,2)
			if tone==last_peal:tone=1 if tone!=1 else (0 if far<.5 else 2)
			last_peal=tone
			var id=THUNDER[tone]
			players[id].pitch_scale=thunder_rng.randf_range(.95,1.055)*lerpf(1.035,.93,far)
			play(id,lerpf(.47,.23,far)*bolt.strength*(.78+.22*weather.rain))
			thunder_count+=1

func update(dt,mode,drive,weather,near):
	storm(dt,mode,weather)
	var active=mode=="play"
	if active: started=true
	if active and sound:
		var pace=absf(drive.speed)/6.
		players.engine.pitch_scale=lerpf(players.engine.pitch_scale,1.+.86*pace+.047*drive.cut,1.-exp(-7.*dt))
		players.blade.pitch_scale=.8+.56*pace
		var wanted=.46*drive.cut*(.075+.122*pace)
		blade=move_toward(blade,wanted,dt*2.9)
		set_gain("engine",.064+.053*pace)
		set_gain("blade",blade)
		set_gain("air",.04+.093*pace)
		set_gain("rain",.38*weather.rain)
		birds-=dt*(1.-weather.rain)*(1.-weather.night)
		if birds<=0.:
			birds=rng.randf_range(7.2,16.3)
			players.bird.pitch_scale=rng.randf_range(.93,1.12)
			play("bird",.021)
		voice(near,weather.night,dt,drive.speed)
		motion=true
	elif motion:
		stop_calls()
		for id in ["engine","air","blade","bird","horn","rain"]: players[id].stop()
		motion=false
		blade=0.
	if not active:
		set_gain("rain",.327*weather.rain if sound and mode in ["photo","time"] else 0.)
	if not sound:
		for id in ["horn","pickup","welcome","bird","rain"]:
			if players[id].playing: players[id].stop()
	set_gain("summer",.39 if music and started and mode in ["play","map","finish","photo","time"] else 0.)
