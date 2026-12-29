extends RefCounted
const U=preload("res://scripts/night_ui.gd")
const RATE:=6.0 # ten real seconds per game minute
const START:=10800
const MINT=Color("96ddd1")
const GOLD=Color("ffcd87")
const INK=Color("071219")
var time_of_day:=float(START)
var last_second:=-1
var hours:Label
var seconds:Label
var paused_clock:Label
var objective:Label
var inventory:Label
var item_icon:Control
var bar:ColorRect
var meter:Control
var last_state:=-1
var status_dot:ColorRect
var torch:Button
var state_label:Label
# 1.12 目标指引：在任务文字后追加最近目标的方向与距离，每 0.2s 刷新一次。
var _guide_accum:=0.0
var _goal:=""
var _guide_shown:=""
# 1.14：手电电量条（按钮内）与体力条（左下）
var battery_bg:ColorRect
var battery_bar:ColorRect
var stamina_bg:ColorRect
var stamina_bar:ColorRect
var _vital_phone:=false

func shade(parent:Control,rect:Rect2,reverse:=false)->void:
	var fade:=GradientTexture2D.new()
	fade.width=384
	fade.height=80
	fade.gradient=Gradient.new()
	fade.gradient.colors=PackedColorArray([Color("061012d9"),Color("091417bc"),Color("09141700")])
	fade.gradient.offsets=PackedFloat32Array([0.0,0.49,1.0])
	fade.fill_from=Vector2.RIGHT if reverse else Vector2.ZERO
	fade.fill_to=Vector2.ZERO if reverse else Vector2.RIGHT
	var bg:=TextureRect.new()
	bg.texture=fade
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(parent,bg,rect.position.x,rect.position.y,rect.size.x,rect.size.y)

func text(parent:Control,caption:String,x:int,y:int,w:int,h:int,px:int,ink:=U.PAPER,align:=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var l:=U.label(parent,caption,x,y,w,h,px,ink,align)
	l.add_theme_color_override("font_shadow_color",Color("020507dd"))
	l.add_theme_constant_override("shadow_offset_y",2)
	l.add_theme_constant_override("shadow_offset_x",0)
	l.add_theme_constant_override("shadow_outline_size",3)
	return l

func plain_button(parent:Control,id:String,x:int,y:int,w:int,h:int)->Button:
	var b:=U.button(parent,"",x,y,w,h)
	b.name=id
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal",U.style(Color.TRANSPARENT))
	b.add_theme_stylebox_override("hover",U.style(Color("98dac622")))
	b.add_theme_stylebox_override("pressed",U.style(Color("80baa83a")))
	return b

func build(ui:Control,game)->void:
	if game.phone:
		_build_phone(ui,game)
		return
	shade(ui,Rect2(0,21,338,84))
	U.rect(ui,28,28,2,66,MINT)
	U.icon(ui,"pulse",42,32,MINT)
	hours=text(ui,"03:00",77,21,94,46,31)
	seconds=text(ui,":00",164,29,36,36,18,MINT)
	var mono:=SystemFont.new()
	mono.font_names=PackedStringArray(["Consolas","Menlo","monospace"])
	mono.font_weight=600
	hours.add_theme_font_override("font",mono)
	seconds.add_theme_font_override("font",mono)
	U.rect(ui,44,62,152,1,Color("d9eddd3d"))
	bar=U.rect(ui,44,62,0,1,MINT)
	game.chapter_label=text(ui,"门诊大厅",44,65,119,30,17)
	text(ui,"1F",166,64,32,30,15,U.MUTED)
	shade(ui,Rect2(883,22,397,52),true)
	var j:=plain_button(ui,"Clues",992,24,151,48)
	U.icon(j,"book",9,12,MINT)
	game.clue_label=text(j,"线索 00",42,0,74,48,17)
	if not game.phone:U.keycap(j,"J",114,12)
	j.pressed.connect(game._open_journal)
	U.rect(ui,1149,38,1,20,Color("c5d9d44c"))
	var pause:=plain_button(ui,"PauseButton",1156,24,98,48)
	U.icon(pause,"pause",10,12)
	if game.phone:text(pause,"暂停",42,0,48,48,18)
	else:U.keycap(pause,"Esc",42,12,43)
	pause.pressed.connect(game._pause)
	inventory=text(ui,"",884,79,365,31,16,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	item_icon=Control.new()
	item_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(ui,item_icon,950,82,24,24)
	item_icon.draw.connect(func():
		item_icon.draw_arc(Vector2(7,12),5,0,TAU,22,GOLD,2,true)
		item_icon.draw_line(Vector2(12,12),Vector2(24,12),GOLD,2,true)
		for x in [18,22]:item_icon.draw_line(Vector2(x,12),Vector2(x,17),GOLD,2,true)
	)
	shade(ui,Rect2(0,635,282,56))
	torch=plain_button(ui,"Torch",24,638,181,50)
	game.flash_button=torch
	game.flash_icon=U.icon(torch,"torch",6,12,MINT)
	text(torch,"手电",40,0,43,50,17)
	status_dot=U.rect(torch,91,21,6,7,U.MUTED)
	state_label=text(torch,"关",105,0,24,50,16,U.MUTED)
	U.keycap(torch,"F",139,13)
	torch.pressed.connect(func():
		if game.player!=null and game.player.input_enabled:game.player.set_flash(not game.player.flash_on)
	)
	_vital_widgets(ui,torch,false)
	meter=Control.new()
	meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(ui,meter,29,578,404,49)
	U.rect(meter,0,3,2,40,GOLD)
	text(meter,"夜班任务",13,0,95,18,13,GOLD)
	objective=text(meter,"",13,17,380,30,17)

func _build_phone(ui:Control,game)->void:
	# 手机专属 HUD：720 逻辑高在常见手机上只有约 411dp，
	# 这里把字号/控件整体放大到 20~24 逻辑像素，并保持右上角与触控层热区一致。
	# Location and clock share one strip; leave the line of sight underneath free.
	var plate:=U.panel(ui,24,18,396,58,Color("091617d9"))
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.rect(plate,0,0,3,58,MINT)
	U.icon(plate,"pulse",14,17,MINT)
	game.chapter_label=text(plate,"门诊大厅",50,0,150,58,24)
	U.rect(plate,204,16,1,26,Color("8eada866"))
	hours=text(plate,"03:00",219,0,91,58,30)
	seconds=text(plate,":00",309,1,62,58,22,MINT)
	bar=U.rect(plate,2,56,0,2,MINT)
	shade(ui,Rect2(944,14,336,74),true)
	var j:=plain_button(ui,"Clues",960,18,148,60)
	U.icon(j,"book",12,18,MINT)
	game.clue_label=text(j,"线索 00",44,0,100,60,23)
	U.rect(ui,1112,40,1,24,Color("c5d9d44c"))
	var pause:=plain_button(ui,"PauseButton",1120,18,130,60)
	U.icon(pause,"pause",16,18)
	text(pause,"暂停",52,0,62,60,23)
	pause.pressed.connect(game._pause)
	inventory=text(ui,"",900,86,340,34,20,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	item_icon=Control.new()
	item_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(ui,item_icon,950,92,24,24)
	item_icon.draw.connect(func():
		item_icon.draw_arc(Vector2(7,12),5,0,TAU,22,GOLD,2,true)
		item_icon.draw_line(Vector2(12,12),Vector2(24,12),GOLD,2,true)
		for x in [18,22]:item_icon.draw_line(Vector2(x,12),Vector2(x,17),GOLD,2,true)
	)
	torch=plain_button(ui,"Torch",24,638,181,50)
	game.flash_button=torch
	game.flash_icon=U.icon(torch,"torch",6,12,MINT)
	text(torch,"手电",40,0,43,50,17)
	status_dot=U.rect(torch,91,21,6,7,U.MUTED)
	state_label=text(torch,"关",105,0,24,50,16,U.MUTED)
	torch.pressed.connect(func():
		if game.player!=null and game.player.input_enabled:game.player.set_flash(not game.player.flash_on)
	)
	_vital_widgets(ui,torch,true)
	meter=Control.new()
	meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(ui,meter,26,86,570,46)
	var ribbon:=U.panel(meter,0,0,540,42,Color("0a1614c7"))
	ribbon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.rect(ribbon,0,0,3,42,GOLD)
	text(ribbon,"任务",14,0,54,42,20,GOLD)
	objective=text(ribbon,"",74,0,460,42,21)

func _vital_widgets(ui:Control, btn:Button, phone_layout:bool)->void:
	# 手电电量条：电脑画在手电按钮下沿；手机端按钮由触控层自绘（原按钮隐藏），改画在右下角按钮正下方。
	_vital_phone=phone_layout
	if phone_layout:
		battery_bg=U.rect(ui,1150,700,92,5,Color("20302f"))
		battery_bar=U.rect(ui,1150,700,92,5,MINT)
		stamina_bg=U.rect(ui,26,700,160,5,Color("20302f"))
		stamina_bar=U.rect(ui,26,700,160,5,MINT)
	else:
		battery_bg=U.rect(btn,38,42,66,4,Color("20302f"))
		battery_bar=U.rect(btn,38,42,66,4,MINT)
		stamina_bg=U.rect(ui,26,696,181,4,Color("20302f"))
		stamina_bar=U.rect(ui,26,696,181,4,MINT)
	for w in [battery_bg,battery_bar,stamina_bg,stamina_bar]:
		w.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stamina_bg.visible=false
	stamina_bar.visible=false

func set_vitals(battery:float, on:bool, low:bool, stamina_val:float, exhausted_flag:bool)->void:
	if battery_bar==null:return
	var bw:float=92.0 if _vital_phone else 66.0
	battery_bar.size.x=bw*clampf(battery,0.0,1.0)
	battery_bar.color=Color("e0673f") if low else (GOLD if on else MINT)
	var sw:float=160.0 if _vital_phone else 181.0
	stamina_bar.size.x=sw*clampf(stamina_val,0.0,1.0)
	stamina_bar.color=Color("e0673f") if exhausted_flag else MINT
	var show_stamina:bool=stamina_val<0.995 or exhausted_flag
	stamina_bg.visible=show_stamina
	stamina_bar.visible=show_stamina

func flash(on:bool,icon:Control)->void:
	icon.modulate=Color("ffbc68") if on else Color.WHITE
	state_label.text="开" if on else "关"
	var col:=GOLD if on else U.MUTED
	state_label.add_theme_color_override("font_color",col)
	status_dot.color=col

func reset(world)->void:
	last_state=-1
	last_second=-1
	time_of_day=START
	set_vitals(1.0,false,false,1.0,false)
	tick(0,world)

func tick(delta:float,world)->void:
	time_of_day=fposmod(time_of_day+delta*RATE,86400.0)
	var t:=floori(time_of_day)
	if t!=last_second:
		last_second=t
		hours.text="%02d:%02d"%[floori(t/3600.0),floori(t/60.0)%60]
		seconds.text=":%02d"%(t%60)
		paused_clock.text=str(world.building_name)+"   /   "+hours.text+seconds.text
	bar.size.x=152.0*fposmod(time_of_day,60.0)/60.0
	var state:int=world.collected.size()*32
	for d in world.doors.values():
		if d.open:state+=1
	var changed:=state!=last_state
	if changed:
		last_state=state
		var got:Array=world.collected
		var keys:=PackedStringArray()
		for id in world.access.KEYS:
			if got.has(id):keys.append(world.access.KEYS[id][0])
		if got.has("badge"):keys.append("门禁卡")
		var count:=int(got.has("bed_key"))+int(got.has("account_key"))
		if count:keys.append("抽屉 %d/2"%count)
		inventory.text="  ·  ".join(keys)
		item_icon.visible=not keys.is_empty()
		item_icon.position.x=1216-inventory.get_theme_font("font").get_string_size(inventory.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	var got:Array=world.collected
	var goal:=""
	# 序章沿用既有钥匙链；其它章节由世界自己给出当前目标。
	if world.doors.has("west"):
		if not got.has("west_key"):goal="在导诊台找挂号处钥匙"
		elif not world.doors.west.open:goal="打开大厅西北角的挂号处门"
		elif not world.flags.has("register"):goal="翻看挂号处的旧挂号簿"
		elif not got.has("rx_key"):goal="在挂号窗口找药房钥匙"
		elif not world.doors.rx.open:goal="穿过候诊区，打开药房正门"
		elif not world.flags.has("rx_order"):goal="在配药桌上找配药单"
		elif not got.has("duty_key"):goal="在配药桌上找值班室钥匙"
		elif not world.doors.duty.open and not world.doors.duty_east.open:goal="从收费处经处置室进入值班室"
		elif not got.has("badge"):goal="在值班室找保安门禁卡"
		elif not world.doors.back_corridor.open:goal="到电梯厅，用门禁卡开后廊铁门"
	elif world.has_method("chapter_goal"):
		goal=world.chapter_goal(got)
	_goal=goal
	_refresh_guide(world,delta,changed)

func _refresh_guide(world,delta:float,force:bool)->void:
	_guide_accum+=delta
	if not force and _guide_accum<0.2:return
	_guide_accum=0.0
	var goal:=_goal
	var text:=goal
	if goal!="" and world.has_method("guide_target"):
		var g=world.guide_target()
		if g is Dictionary and not g.is_empty():
			var cam:Camera3D=world.get_viewport().get_camera_3d()
			if cam!=null:
				var d:Vector3=g["pos"]-cam.global_position
				d.y=0.0
				var dist:=d.length()
				var fwd:Vector3=-cam.global_transform.basis.z
				var f:=Vector2(fwd.x,fwd.z)
				if f.length()>0.001:f=f.normalized()
				var v:=Vector2(d.x,d.z)
				if v.length()>0.001:v=v.normalized()
				var ang:=rad_to_deg(absf(f.angle_to(v)))
				var left:=(f.x*v.y-f.y*v.x)<0.0
				var side:=""
				if ang<22.0:side="正前"
				elif ang<67.0:side=("左前" if left else "右前")
				elif ang<118.0:side=("左侧" if left else "右侧")
				else:side="身后"
				text="%s · %d米%s"%[goal,int(round(dist)),side]
	if text==_guide_shown and not force:return
	_guide_shown=text
	objective.text=text
	if objective.get_parent() is Panel:
		var width:=objective.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,objective.get_theme_font_size("font_size")).x
		objective.get_parent().size.x=clampf(90.0+width,165.0,540.0)
	meter.visible=goal!=""


