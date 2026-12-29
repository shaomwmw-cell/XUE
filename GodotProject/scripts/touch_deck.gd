extends Control

# 手机端触控层（用户实测后 v2 精简重做）：
# 1) 默认只保留左下摇杆提示、右下小号「手电」、右上小「⋯」；「调查/拾取/开门」只在附近有目标时出现。
# 2) 「跳跃 / 下蹲」收进「⋯」弹层：点开后出现，执行一次自动收起；收起时不再占用命中区。
# 3) 幽灵热区全部取消：没有画出来的按钮不再拦截滑动视角，右侧约 85% 区域都能滑动看。
# 4) 控件常驻可见（空闲只淡到 0.68），删除双击手电/上下滑手势；点击/拖动视角互不抢事件。
# 5) 左手模式镜像全部控件；首次进图显示一条轻量提示，暂停菜单「操作说明」可重看。
const U=preload("res://scripts/night_ui.gd")
const VS=preload("res://scripts/visual_settings.gd")
const TEXT="#e5ecdf"
const HOME_RIGHT=Vector2(155,550)
const LIMIT=80.0
const IDLE_FADE=6.0
const IDLE_ALPHA=0.68
const TOGGLE_RIGHT=Vector2(1212,152)
const TOGGLE_R=34.0
const PRESS_SLOP=24.0
const HINT_SECONDS=10.0
const ONBOARD_CFG="user://onboarding.cfg"
# lamp：右下小号常驻；use：仅 can_use 时显示；jump/low：仅展开时显示。
const TARGETS_RIGHT={
	"use":[Vector2(1180,516),60.0,"调查"],
	"lamp":[Vector2(1196,648),44.0,"手电"],
	"jump":[Vector2(1074,552),44.0,"跳跃"],
	"low":[Vector2(1074,648),44.0,"下蹲"]
}
var game
var move_id:=-1
var view_id:=-1
var center:=HOME_RIGHT
var home:=HOME_RIGHT
var toggle_pos:=TOGGLE_RIGHT
var targets:Dictionary={}
var axis:=Vector2.ZERO
var view_last:=Vector2.ZERO
var view_start:=Vector2.ZERO
var pressed:Dictionary={}
var last_style:=-1
var can_use:=false
var running:=false
var enabled:=false
var expanded:=false
var idle:=0.0
var alpha:=1.0
var left_mode:=false
var layout_ready:=false
var hints_left:=0.0
var hints_done:=false
var hint_clock:=0.0

static func wanted()->bool:
	return OS.has_feature("mobile") or OS.has_feature("patrol_phone") or "--phone" in OS.get_cmdline_user_args()

func _load_hints()->void:
	var c:=ConfigFile.new()
	if c.load(ONBOARD_CFG)!=OK:
		hints_done=false
	else:
		hints_done=bool(c.get_value("ui","touch_hints_v1",false))
	if not hints_done:hints_left=HINT_SECONDS

func _finish_hints()->void:
	if hints_done:return
	hints_done=true
	hints_left=0.0
	var c:=ConfigFile.new()
	c.set_value("ui","touch_hints_v1",true)
	c.save(ONBOARD_CFG)
	queue_redraw()

func show_onboarding()->void:
	# 暂停菜单「操作说明」调用：只显示提示条，不自动展开按钮。
	hints_left=HINT_SECONDS
	hint_clock=0.0
	queue_redraw()

func mount(parent:Control,scene)->void:
	game=scene
	name="TouchDeck"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(parent,self,0,0,1280,720)
	game.flash_button.hide()
	_ensure_layout()
	_load_hints()
	hide()

func _ensure_layout()->void:
	var want_left:bool=VS.left_handed
	if layout_ready and want_left==left_mode:return
	left_mode=want_left
	layout_ready=true
	if not want_left:
		home=HOME_RIGHT
		toggle_pos=TOGGLE_RIGHT
		targets=TARGETS_RIGHT.duplicate(true)
	else:
		home=Vector2(1280.0-HOME_RIGHT.x,HOME_RIGHT.y)
		toggle_pos=Vector2(1280.0-TOGGLE_RIGHT.x,218.0)
		var t:Dictionary={}
		for k:String in TARGETS_RIGHT:
			var v:Array=TARGETS_RIGHT[k].duplicate()
			v[0]=Vector2(1280.0-float(v[0].x),float(v[0].y))
			t[k]=v
		targets=t
	expanded=false
	release_all_axes()
	queue_redraw()

func release_all_axes()->void:
	move_id=-1
	view_id=-1
	center=home
	axis=Vector2.ZERO
	pressed.clear()
	running=false
	if game!=null and is_instance_valid(game.player):
		game.player.joy_move=Vector2.ZERO
		game.player.joy_active=false
		game.player.joy_run=false

func release_all()->void:
	release_all_axes()
	expanded=false
	idle=0.0
	alpha=1.0
	modulate.a=1.0
	queue_redraw()

func available()->bool:
	return not game.loading_busy and game.in_game and game.player!=null and game.player.input_enabled and game.world.staged.is_empty()

func _wake()->void:
	idle=0.0
	alpha=1.0
	modulate.a=1.0

func _process(dt:float)->void:
	_ensure_layout()
	var active:=available()
	if enabled!=active:
		enabled=active
		visible=active
		release_all_axes()
		expanded=false
	if not active:return
	can_use=game.prompt_bg.visible and not game.player.airborne
	var busy:=move_id!=-1 or view_id!=-1 or not pressed.is_empty()
	if busy:idle=0.0
	else:idle+=dt
	var target:=1.0 if idle<IDLE_FADE else IDLE_ALPHA
	if absf(alpha-target)>0.001:
		alpha=move_toward(alpha,target,dt*2.6)
		modulate.a=alpha
	if hints_left>0.0:
		hints_left=maxf(0.0,hints_left-dt)
		hint_clock+=dt
		queue_redraw()
		if hints_left<=0.0:_finish_hints()
	var state:=int(game.player.crouching)+2*int(game.player.flash_on)+4*int(can_use)+8*int(game.player.airborne)+16*int(expanded)+32*int(move_id!=-1)+64*int(hints_left>0.0)+128*int(left_mode)
	if state!=last_style:
		last_style=state
		queue_redraw()

func direction(pos:Vector2)->void:
	var amount:=(pos-center)/LIMIT
	axis=amount.limit_length()
	var speed:=smoothstep(0.045,0.62,axis.length())
	var p=game.player
	p.joy_active=true
	p.joy_move=axis.normalized()*speed
	running=amount.length()>0.92 and not p.crouching
	p.joy_run=running
	queue_redraw()

func _tap(pos:Vector2)->void:
	# 点一下右侧空白（能交互时）等同调查键，不必精准按圆钮。
	if can_use:
		game.player.try_use()

func _finish_view(pos:Vector2)->void:
	if (pos-view_start).length()<26.0:_tap(pos)

func _look_zone(pos:Vector2)->bool:
	if left_mode:
		return pos.x<=795.0 and (pos.x<=755.0 or pos.y<=250.0)
	return pos.x>=485.0 and (pos.x>=525.0 or pos.y<=250.0)

func _move_zone(pos:Vector2)->bool:
	if pos.y<=250.0:return false
	if left_mode:return pos.x>755.0
	return pos.x<525.0

func _hit_action(pos:Vector2)->String:
	for k:String in targets:
		if k=="use" and not can_use:continue
		if (k=="jump" or k=="low") and not expanded:continue
		var hit:float=float(targets[k][1])+4.0
		if pos.distance_to(targets[k][0])<=hit:
			return k
	return ""

func _input(e:InputEvent)->void:
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag):return
	if not available():return
	_ensure_layout()
	var pt:Vector2=e.position-game.ui_frame.position
	# 按在按钮上后发生明显拖动：取消该按钮并接管为视角滑动，避免滑屏误触。
	if e is InputEventScreenDrag and pressed.has(e.index):
		var rec:Dictionary=pressed[e.index]
		if pt.distance_to(rec["pos"])>PRESS_SLOP:
			pressed.erase(e.index)
			if view_id==-1:
				view_id=e.index
				view_last=pt
				view_start=rec["pos"]
				game.player.slide_look((pt-rec["pos"]).limit_length(180))
			queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenDrag:
		if e.index==move_id:direction(pt)
		elif e.index==view_id:
			var delta:Vector2=pt-view_last
			view_last=pt
			game.player.slide_look(delta.limit_length(180))
		else:return
	elif e is InputEventScreenTouch:
		if not e.pressed or e.canceled:
			if e.index==move_id:
				move_id=-1
				game.player.joy_move=Vector2.ZERO
				game.player.joy_active=false
				game.player.joy_run=false
				center=home
				axis=Vector2.ZERO
				running=false
			elif e.index==view_id:
				if not e.canceled:_finish_view(pt)
				view_id=-1
			elif pressed.has(e.index):
				var rec:Dictionary=pressed[e.index]
				pressed.erase(e.index)
				if not e.canceled and pt.distance_to(rec["pos"])<PRESS_SLOP:
					var p=game.player
					match String(rec["action"]):
						"pause":
							release_all()
							game._pause()
						"journal":
							release_all()
							game._open_journal()
						"use":p.try_use()
						"low":
							p.try_crouch()
							expanded=false
						"lamp":
							p.set_flash(not p.flash_on)
							VS.haptic(10)
						"jump":
							p.try_jump()
							expanded=false
					queue_redraw()
				if not available():release_all()
			else:return
			queue_redraw()
		else:
			_wake()
			var pos:Vector2=pt
			if pos.distance_to(toggle_pos)<=TOGGLE_R+8.0:
				expanded=not expanded
				VS.haptic(8)
				queue_redraw()
			elif Rect2(960,18,148,60).has_point(pos) or Rect2(1120,18,130,60).has_point(pos):
				# Commit on release so a camera swipe never opens a modal by mistake.
				pressed[e.index]={"action":"pause" if pos.x>=1120 else "journal","pos":pos}
			else:
				var action:=_hit_action(pos)
				if action!="":
					pressed[e.index]={"action":action,"pos":pos}
					queue_redraw()
				elif _move_zone(pos) and move_id==-1:
					move_id=e.index
					center=pos.clamp(Vector2(847,313),Vector2(1181,601)) if left_mode else pos.clamp(Vector2(99,313),Vector2(433,601))
					if pos.distance_to(home)<93:center=home
					direction(pos)
				elif _look_zone(pos) and view_id==-1:
					view_id=e.index
					view_last=pos
					view_start=pos
	else:return
	get_viewport().set_input_as_handled()

func _text(s:String,at:Vector2,px:int,col:Color)->void:
	draw_string(get_theme_default_font(),at+Vector2(-84,px*0.36),s,HORIZONTAL_ALIGNMENT_CENTER,168,px,col)

func _draw()->void:
	if not available():return
	var tint:=U.TEAL if not running else Color("ffc885")
	# 左下摇杆：常驻淡弧，按下才浮现完整摇杆。
	if move_id==-1:
		draw_arc(home,66,PI*0.60,PI*1.40,28,Color("88c9bd46"),2.0,true)
		draw_arc(home,66,PI*1.60,PI*2.40,28,Color("88c9bd38"),2.0,true)
		_text("滑动移动",home,18,Color("e5ecdf80"))
	else:
		draw_circle(center,92,Color("06141961"),true,-1,true)
		draw_arc(center,91,0,TAU,72,Color("a0cec47c"),2.0,true)
		for i in 4:
			var v:=Vector2.UP.rotated(i*PI/2)
			var h:=v.orthogonal()
			draw_polyline(PackedVector2Array([center+v*69+h*8,center+v*77,center+v*69-h*8]),tint,2.5,true)
		draw_circle(center+axis*LIMIT,35,Color("92b5a588"),true,-1,true)
		draw_arc(center+axis*LIMIT,35,0,TAU,40,Color("cce6dcbb"),2.0,true)
		if axis.length()>0.66:_text("奔跑" if running else "外推奔跑",center-Vector2(0,110),19,tint)
	# 手电：右下小号常驻（不挡视野）。
	var lamp_c:Vector2=targets["lamp"][0]
	var lamp_r:float=float(targets["lamp"][1])
	var lamp_on:=bool(game.player.flash_on)
	draw_circle(lamp_c,lamp_r,Color("61431d9e") if lamp_on else Color("07161999"),true,-1,true)
	draw_arc(lamp_c,lamp_r-1,0,TAU,48,Color("ffda94") if lamp_on else Color("f3ead4aa"),2.0,true)
	var lamp_ink:=Color("ffda94") if lamp_on else U.PAPER
	_text("手电",lamp_c-Vector2(0,10),21,lamp_ink)
	_text("已开" if lamp_on else "已关",lamp_c+Vector2(0,14),16,lamp_ink)
	# 调查：仅在附近可交互时浮出（没有幽灵热区）。
	if can_use:
		var uc:Vector2=targets["use"][0]
		var ur:float=float(targets["use"][1])
		var lit_press:=false
		for rec in pressed.values():
			if rec["action"]=="use":lit_press=true
		draw_circle(uc,ur,Color("316261d6") if lit_press else Color("61431d9e"),true,-1,true)
		draw_arc(uc,ur-1,0,TAU,64,Color("ffda94"),2.2,true)
		var lbl:String="调查"
		if game.prompt_label.text.begins_with("拿取"):lbl="拾取"
		elif game.prompt_label.text.contains("解锁"):lbl="开门"
		draw_arc(uc,ur-10,0.25,PI-0.25,25,Color("ffda94"),1.8,true)
		draw_arc(uc,ur-10,PI+0.25,TAU-0.25,25,Color("ffda94"),1.8,true)
		_text(lbl,uc,26,Color("ffda94"))
	# 展开弹层：跳跃 / 下蹲（仅展开时绘制与可点，执行一次自动收起）。
	if expanded:
		for k in ["jump","low"]:
			var c:Vector2=targets[k][0]
			var r:float=float(targets[k][1])
			var lit:bool=(k=="low" and game.player.crouching) or (k=="jump" and game.player.airborne)
			var ink:=Color("ffda94") if lit else Color("f3ead4cc")
			var fill:=Color("61431d9e") if lit else Color("071619a8")
			for rec in pressed.values():
				if rec["action"]==k:fill=Color("316261d6")
			draw_circle(c,r,fill,true,-1,true)
			draw_arc(c,r-1,0,TAU,48,ink*Color(1,1,1,0.75 if lit else 0.5),2.0,true)
			var label:String="站起" if (k=="low" and game.player.crouching) else str(targets[k][2])
			_text(label,c,21,ink)
	# 「⋯」：小而常驻，点开/收起更多动作。
	var tc:=Color("ffda94e0") if expanded else Color("a8c4bacc")
	draw_circle(toggle_pos,TOGGLE_R,Color("071619aa"),true,-1,true)
	draw_arc(toggle_pos,TOGGLE_R,0,TAU,40,tc,2.0,true)
	for i in [-1,0,1]:
		draw_circle(toggle_pos+Vector2(i*7,0),2.2,tc,true,-1,true)
	_text("更多",toggle_pos+Vector2(0,TOGGLE_R+13),15,Color("a8c4baa0"))
	# 轻量首进提示条：只占顶部一条，10 秒后消失。
	if hints_left>0.0:
		var pulse:=2.0+sin(hint_clock*6.0)*2.0
		# 1.12：任务条现在带方向距离，最宽会到 566；新手提示右移到它后面避免叠字。
		var guide:=Rect2(584,90,538,50)
		draw_rect(guide,Color("061219e6"),true)
		draw_rect(guide,Color("d1d7c55a"),false,1.5)
		var l1:String=("右摇杆移动(外推奔跑) · 左侧滑看 · 左下 手电" if left_mode else "左摇杆移动(外推奔跑) · 右侧滑看 · 右下 手电")
		draw_string(get_theme_default_font(),Vector2(600,115),l1,HORIZONTAL_ALIGNMENT_LEFT,510,17,Color(TEXT))
		draw_string(get_theme_default_font(),Vector2(600,137),"靠近物品会出现「调查/拾取」· 右上「⋯」里有跳跃/下蹲",HORIZONTAL_ALIGNMENT_LEFT,510,15,Color("ffda9ece"))
		draw_arc(lamp_c,lamp_r+5.0+pulse,0,TAU,40,Color("ffda94d0"),2.2,true)
