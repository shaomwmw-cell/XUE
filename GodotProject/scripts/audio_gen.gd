extends Node
class_name AudioGen

# 离线制作的非音乐拟音：不再让主线程每帧生成整段白噪声。
var enabled:=true
var ambient_on_setting:=false
var gain:=0.64
var sounds:Dictionary={}
var voices:Array[AudioStreamPlayer]=[]
var sources:Array[AudioStreamPlayer3D]=[]
var last_tile:=-1
const FOLEY_BUS:="Ward Reflections"
var air:AudioStreamPlayer
var scream_stream: AudioStreamWAV
var screamer: AudioStreamPlayer
var scream_variants:Array=[]
var scream_turn:=0
var bed:AudioStreamPlayer
var bed_stream:AudioStreamWAV
var previous_step:=-1
var last_play:Dictionary={}
var rng:=RandomNumberGenerator.new()
# 环境事件（滴水 / 门轴 / 管道 / 风 / 远处关门）：不进 sounds 字典，保持 23 条拟音计数。
var amb_events:Array=[]
var amb_voice:AudioStreamPlayer
var amb_clock:=0.0
var amb_last:=-1
# 1.12：恐怖事件拟音（落地/炸灯/闷响/低语）单独存放，保持 sounds 仍为 23 条。
var extras:Dictionary={}
# 1.12：旁白语音（res://assets/voice/<id>.res），独立播放器，不占拟音池。
var voice_player:AudioStreamPlayer
var voice_cache:Dictionary={}
var current_voice:String=""
# 1.14：夜班心电（紧张值）循环心跳，独立 2D 播放器，音量/速率随紧张度走。
var heart_player:AudioStreamPlayer
var heart_level:float=0.0
# 1.20：lostwave（CC0）生成的恐怖音效/配乐（21 条），独立字典与播放器，不动既有 23 条 sounds / 4 条 extras / 8 条 amb_events。
var scares:Dictionary={}
var scare_2d:AudioStreamPlayer
var music_player:AudioStreamPlayer
var music_id:String=""
const SCARE_IDS:=["sc_stinger1","sc_stinger2","sc_stinger3","sc_whisper1","sc_whisper2","sc_breath",
	"sc_scrape","sc_impact","sc_slam","sc_drip","sc_fluorescent","sc_static","sc_crt","sc_radio","sc_numbers",
	"sc_hum","sc_murmur","sc_vhs","sc_whoosh","sc_step_slow","m_musicbox"]
const SCARE_LOOPS:=["m_musicbox"]

func _ready()->void:
	rng.randomize()
	for id in ["shoe0","shoe1","shoe2","shoe3","shoe4","paper","click","impact","bell","lock","key","door","air","lift","phone","line","relay","cloth","drawer","knock","tile0","tile1","tile2"]:
		sounds[id]=load("res://assets/foley/"+id+".res")
	for i in 4:
		var voice:=AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	if AudioServer.get_bus_index(FOLEY_BUS)==-1:
		var index:=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index,FOLEY_BUS)
		var room:=AudioEffectReverb.new()
		room.room_size=0.43
		room.damping=0.73
		room.predelay_msec=24
		room.wet=0.106
		room.dry=0.98
		AudioServer.add_bus_effect(index,room)
	for i in 12:
		var v:=AudioStreamPlayer3D.new()
		v.bus=FOLEY_BUS
		v.unit_size=1.6
		v.max_distance=14.0
		v.max_db=0
		v.attenuation_filter_cutoff_hz=4500
		v.panning_strength=0.84
		add_child(v)
		sources.append(v)
	air=AudioStreamPlayer.new()
	air.stream=sounds.air
	add_child(air)
	# 贴脸尖叫走独立播放器：不进 sounds 字典（不破坏既有样本数回归），
	# 也不带房间混响，贴脸声要干、要冲。
	scream_stream=load("res://assets/foley/scream.res")
	scream_variants=[scream_stream,load("res://assets/foley/scream2.res"),load("res://assets/foley/scream3.res")]
	bed_stream=load("res://assets/foley/amb_bed.res")
	screamer=AudioStreamPlayer.new()
	add_child(screamer)
	# 病房底噪独立播放器：不放进 sounds 字典，保持 23 条既有拟音计数。
	bed=AudioStreamPlayer.new()
	bed.stream=bed_stream
	add_child(bed)
	amb_voice=AudioStreamPlayer.new()
	add_child(amb_voice)
	for id in ["amb_drip1","amb_drip2","amb_creak1","amb_creak2","amb_pipe1","amb_pipe2","amb_gust1","amb_slam1"]:
		var path: String = "res://assets/foley/"+str(id)+".res"
		if ResourceLoader.exists(path):amb_events.append(load(path))
	for id in ["extra_clatter","extra_glass","extra_thud","extra_whisper"]:
		var epath: String = "res://assets/foley/"+str(id)+".res"
		if ResourceLoader.exists(epath):extras[id]=load(epath)
	voice_player=AudioStreamPlayer.new()
	voice_player.bus=FOLEY_BUS
	add_child(voice_player)
	heart_player=AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/foley/extra_heartbeat.res"):
		heart_player.stream=load("res://assets/foley/extra_heartbeat.res")
	add_child(heart_player)
	for id in SCARE_IDS:
		var spath: String = "res://assets/foley/"+str(id)+".res"
		if ResourceLoader.exists(spath): scares[id]=load(spath)
	scare_2d=AudioStreamPlayer.new()
	add_child(scare_2d)
	music_player=AudioStreamPlayer.new()
	music_player.bus=FOLEY_BUS
	add_child(music_player)

func _play(id:String,volume:float=1.0,cooldown:int=160,pitch_var:=0.04)->void:
	if not enabled or gain<=0:return
	var now:=Time.get_ticks_msec()
	if now-int(last_play.get(id,-10000))<cooldown:return
	for voice in voices:
		if voice.playing:continue
		last_play[id]=now
		voice.stream=sounds[id]
		voice.set_meta("volume",volume)
		voice.volume_db=linear_to_db(gain*volume)
		voice.pitch_scale=rng.randf_range(1.0-pitch_var,1.0+pitch_var)
		voice.play()
		return

func _process(delta:float)->void:
	if not enabled or gain<=0 or not ambient_on_setting or amb_events.is_empty():return
	amb_clock-=delta
	if amb_clock>0:return
	amb_clock=rng.randf_range(5.0,12.0)
	var pick:=rng.randi_range(0,amb_events.size()-1)
	if amb_events.size()>1 and pick==amb_last:pick=(pick+1)%amb_events.size()
	amb_last=pick
	amb_voice.stream=amb_events[pick]
	# 比脚步轻一档：事件只做远场点缀，不抢焦点。
	amb_voice.volume_db=linear_to_db(gain*rng.randf_range(0.20,0.36))
	amb_voice.pitch_scale=rng.randf_range(0.92,1.08)
	amb_voice.play()

# 位置声与玩家自身拟音分池，连按不截断远处的声音。
func at(id:String,point:Vector3,volume:=1.0,cooldown:=170)->void:
	if not enabled or gain<=0:return
	var now:=Time.get_ticks_msec()
	if now-int(last_play.get(id,-10000))<cooldown:return
	for voice in sources:
		if voice.playing:continue
		var stream:AudioStream=sounds.get(id,extras.get(id,scares.get(id,null)))
		if stream==null:return
		last_play[id]=now
		voice.stream=stream
		voice.global_position=point
		voice.set_meta("volume",volume)
		voice.volume_db=linear_to_db(gain*volume)
		voice.pitch_scale=rng.randf_range(0.98,1.02)
		voice.play()
		return

func stop_at(id:String)->void:
	for v in sources:
		if v.stream==sounds[id]:v.stop()

func stop_actions()->void:
	for v in sources:v.stop()
	for v in voices:v.stop()
	if screamer!=null:screamer.stop()
	if amb_voice!=null:amb_voice.stop()
	if voice_player!=null:voice_player.stop()
	if heart_player!=null:heart_player.stop()
	if scare_2d!=null:scare_2d.stop()
	if music_player!=null:music_player.stop()
	music_id=""
	heart_level=0.0
	current_voice=""
	last_play.clear()

# 1.20：非定位恐怖音效（冲击 stinger / 呼吸 / 心跳 / 哼唱 / 电流 / 音乐盒）：2D 播放，全局可闻。
func scare_cue(id:String, volume:float=0.9, pitch_var:float=0.0)->void:
	if not enabled or gain<=0 or scare_2d==null or not scares.has(id):return
	var now:=Time.get_ticks_msec()
	if now-int(last_play.get(id,-100000))<500:return
	last_play[id]=now
	scare_2d.stream=scares[id]
	scare_2d.set_meta("volume",volume)
	scare_2d.volume_db=linear_to_db(gain*volume)
	scare_2d.pitch_scale=1.0 if pitch_var<=0.0 else rng.randf_range(1.0-pitch_var,1.0+pitch_var)
	scare_2d.play()

# 1.20：循环氛围配乐（m_musicbox / m_dark_amb / sc_drone / sc_amb）：同一时间只播一首；id="" 停。
func start_music(id:String, volume:float=0.42)->void:
	if music_player==null:return
	if not enabled or gain<=0 or id=="" or not scares.has(id):
		stop_music();return
	if music_player.playing and music_id==id:return
	music_id=id
	music_player.stream=scares[id]
	music_player.set_meta("volume",volume)
	music_player.volume_db=linear_to_db(gain*volume)
	music_player.play()

func stop_music()->void:
	if music_player!=null and music_player.playing:music_player.stop()
	music_id=""

func step(sprinting:bool=false,crouching:bool=false,tile:bool=false)->void:
	var scale:=0.39 if crouching else (1.04 if sprinting else 0.73)
	if tile:
		last_tile=(last_tile+rng.randi_range(1,2))%3
		_play("tile"+str(last_tile),scale,110,0.09)
		# 偶尔叠一层很轻的鞋底摩擦，打破每步完全一样的瓷砖声
		if rng.randf()<0.22:_play("shoe"+str(rng.randi_range(0,4)),scale*0.42,110,0.12)
	else:
		previous_step=(previous_step+rng.randi_range(1,4))%5
		_play("shoe"+str(previous_step),scale,110,0.09)
		if crouching and rng.randf()<0.30:_play("cloth",scale*0.34,110,0.10)
func switch_click()->void:_play("click",0.87)

func set_ambient(on:bool)->void:
	ambient_on_setting=on
	if on and gain>0:
		air.volume_db=linear_to_db(gain*3.0)
		if not air.playing:air.play()
	else:air.stop()
	# 环境底噪：只在场景里以极低音量铺一层，不盖过事件音与手电。
	if on and gain>0 and enabled and bed!=null and bed.stream!=null:
		bed.volume_db=linear_to_db(gain*0.15)
		if not bed.playing:bed.play()
	elif bed!=null:bed.stop()
	if amb_voice!=null:
		if on and gain>0:
			if amb_clock<=0.0:amb_clock=rng.randf_range(4.0,8.0)
		else:
			amb_voice.stop()
	# 1.20：暂停/离场时配乐一起停，恢复氛围不自动续播（由章节事件重新触发）。
	if not on and music_player!=null and music_player.playing:
		music_player.stop()
		music_id=""

func set_gain(value:float)->void:
	gain=clampf(value,0,1)
	if gain<=0:stop_actions()
	else:
		for v in sources:
			if v.playing:v.volume_db=linear_to_db(gain*float(v.get_meta("volume",1.0)))
		for v in voices:
			if v.playing:v.volume_db=linear_to_db(gain*float(v.get_meta("volume",1.0)))
		if voice_player!=null and voice_player.playing:voice_player.volume_db=linear_to_db(gain*0.96)
		if heart_player!=null and heart_player.playing:heart_player.volume_db=linear_to_db(gain*(0.10+0.52*heart_level))
		if scare_2d!=null and scare_2d.playing:scare_2d.volume_db=linear_to_db(gain*float(scare_2d.get_meta("volume",0.9)))
		if music_player!=null and music_player.playing:music_player.volume_db=linear_to_db(gain*float(music_player.get_meta("volume",0.42)))
	set_ambient(ambient_on_setting)

func scream()->void:
	if not enabled or gain<=0 or scream_stream==null:return
	var now:=Time.get_ticks_msec()
	if now-int(last_play.get("scream",-10000))<1200:return
	last_play["scream"]=now
	if not scream_variants.is_empty():
		scream_turn=(scream_turn+1)%scream_variants.size()
		scream_stream=scream_variants[scream_turn]
		screamer.stream=scream_stream
		screamer.pitch_scale=1.0 if scream_turn==0 else rng.randf_range(0.97,1.035)
	else:
		screamer.stream=scream_stream
	screamer.volume_db=linear_to_db(gain*0.98)
	screamer.play()

# 旁白语音：一行一句，新台词会打断上一句；语音资源不存在时静默（字幕仍显示）。
func play_voice(id:String)->void:
	if not enabled or gain<=0:return
	if not voice_cache.has(id):
		var path:String="res://assets/voice/"+id+".res"
		if not ResourceLoader.exists(path):
			voice_cache[id]=null
			return
		voice_cache[id]=load(path)
	var stream:AudioStream=voice_cache[id]
	if stream==null or voice_player==null:return
	voice_player.stream=stream
	voice_player.volume_db=linear_to_db(gain*0.96)
	voice_player.play()
	current_voice=id

func stop_voice()->void:
	if voice_player!=null:voice_player.stop()
	current_voice=""

# 1.14 心跳：level 0~1；<=0.02 停播，否则按紧张度调音量与速率（越紧张越快越响）。
func set_heartbeat(level:float)->void:
	heart_level=clampf(level,0.0,1.0)
	if heart_player==null or heart_player.stream==null:return
	if not enabled or gain<=0 or heart_level<=0.02:
		if heart_player.playing:heart_player.stop()
		return
	heart_player.volume_db=linear_to_db(gain*(0.10+0.52*heart_level))
	heart_player.pitch_scale=0.86+0.32*heart_level
	if not heart_player.playing:heart_player.play()

func is_enabled()->bool:return enabled
func set_enabled(v:bool)->void:
	enabled=v
	if not enabled:
		stop_actions()
		if bed!=null:bed.stop()
		if voice_player!=null:voice_player.stop()


