extends RefCounted

const U = preload("res://scripts/night_ui.gd")
const NightCase = preload("res://scripts/night_case.gd")
const Archive = [
	["第三次挂号","密封的底联写着三次挂号时间，最后一次是明天凌晨。病人照片里，你正背对挂号处，伸手摸向这只柜子。"],
	["空床交接单","东床送洗，西床封存。值班栏里有两种笔迹，两个人都签了你的名字。背面的印章还沾着血。"]
]
var game
var world
var console := preload("res://scripts/shift_console.gd").new()
var status := {}
var first := ""
var operator := 0
var remaining := 0.0
# 1.29 P0-03：房主权威的 12 秒合闸截止时间（ms），避免帧率/插值造成两端规则不一致。
const BREAKER_SECONDS := 12.0
var breaker_deadline := 0
var breaker_team := false
var finished := false
var cleared := false
var shield := 0
var cover: Control
var hint: Label
var original_eye := Transform3D.IDENTITY
var leave: Button
var hunter
var director
var intensity := 1
var pending := {}
# 1.32 P2：本局谜案种子（房主抽取，快照/存档下发，各端确定性派生答案与线索）。
var case_seed := 0
var case: Dictionary = {}

func setup(host) -> void:
	game = host
	console.setup(host)
	console.on_code = func(code): request("unlock",code)
	cover = Control.new()
	U.put(host.ui_frame,cover,0,0,1280,720)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for y in [0,390]:
		var strip := U.rect(cover,0,y,1280,330,Color("030809ef"))
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint = U.label(cover,"",190,208,900,68,27,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	leave = U.button(cover,"离开更衣柜",480,465,320,72,true)
	leave.pressed.connect(_exit_cover)
	cover.hide()

func begin(w) -> void:
	world = w
	cleared = false
	director = preload("res://scripts/haunt_director.gd").new()
	director.world = w
	hunter = preload("res://scripts/ward_hunter.gd").new()
	hunter.setup(w)
	game.player.special_use = interact
	game.player.assist_prompt = assist
	first = ""
	operator = 0
	remaining = 0.0
	breaker_deadline = 0
	breaker_team = false
	shield = 0
	finished = false
	status.clear()
	case_seed = 0
	case = {}
	if authority(): set_case(NightCase.new_seed())
	world.equipment.refresh(world.flags)

# 1.32 P2：由种子确定性派生答案、线索与事件池；房主开局抽取，客端从 shift_state 应用。
func set_case(seed: int) -> void:
	if seed <= 0: return
	case_seed = seed
	case = NightCase.make(seed, game.chapter)
	if world != null and world.equipment != null and world.equipment.has_method("set_code"):
		world.equipment.set_code(str(case.code))
	if world != null and world.has_method("apply_case"):
		world.apply_case(case)
	if director != null and director.has_method("set_pool"):
		director.set_pool(case.pool, case.glitch)

func case_code() -> String:
	return str(case.get("code", ""))

func complete() -> void:
	cleared = true
	status.clear()
	if cover.visible: _restore_view()
	if console.visible: console.close()
	if hunter != null: hunter.repel()

func stop() -> void:
	if console.visible: console.close()
	if cover.visible: _restore_view()
	status.clear()
	finished = false
	if hunter != null: hunter.dispose()
	if director != null: director.dispose()
	hunter = null
	director = null
	world = null
	pending.clear()

func online() -> bool:
	return game.net != null and game.net.active

func authority() -> bool:
	return not online() or game.net.is_host

func me() -> int:
	return game.my_seat_id() if online() else 1

func position_of(id: int) -> Vector3:
	if id == me(): return game.player.global_position
	var conn := int(game.conn_by_seat.get(id, id))
	if game.remote_targets.has(conn): return game.remote_targets[conn].p
	return Vector3.INF

func nearby(id: int, p: Vector3, radius: float) -> bool:
	var source := position_of(id)
	return source.is_finite() and source.distance_to(Vector3(p.x,source.y,p.z)) <= radius and world._clear_path(source + Vector3.UP * 1.3,p,"item")

func partner() -> int:
	var cam: Camera3D = game.player.camera
	for id in game.conn_by_seat.keys():
		var point := position_of(id) + Vector3.UP * 0.85
		if not nearby(me(),point,2.2): continue
		if -cam.global_basis.z.dot((point-cam.global_position).normalized()) > 0.65 and status.get(str(id),"") in ["","down"]:
			if status.has(str(id)) or shield == me(): return id
	return 0

func assist() -> String:
	if status.is_empty() and shield == 0: return ""
	var id := partner()
	if id == 0: return ""
	world.aim_point = position_of(id) + Vector3.UP * 0.85
	return "扶起队友" if status.has(str(id)) else "递给队友 · 护身符"

func interact(target: Dictionary) -> bool:
	if blocked(): return true
	var id := partner()
	if id != 0:
		request("assist",str(id))
		return true
	if target.get("type") != "item" or target.ref.kind != "unit": return false
	var item: Dictionary = target.ref
	match item.unit:
		"screen":
			if world.flags.has("circuit"): console.open(true)
			else: game._show_subtitle("监控断电。先接通东西两路配电箱。")
		"safe":
			if world.flags.has("archive_open"):
				move_through(world.equipment.VAULT + Vector3(0,0,1.36),0.0)
			elif world.flags.has("circuit"): console.open(false)
			else: game._show_subtitle("电子锁没电。配电箱亮绿灯后，去监控台找封条号码。")
		"return":
			var safe: Dictionary = world.equipment.units.unit_3
			var p: Vector3 = safe.pos + safe.node.basis.z * 1.05
			p.y = 0
			move_through(p, safe.node.rotation.y + PI)
		"file_drawer": request("file","")
		_: request("unit",item.id)
	return true

func move_through(pos: Vector3, yaw: float) -> void:
	game.player.position = pos
	game.player.yaw = yaw
	game.player.pitch = 0
	game.player.vel_smooth = Vector2.ZERO
	game.audio.at("door",pos+Vector3.UP)

func request(action: String, value: String) -> void:
	if authority(): resolve(me(),action,value)
	else: game.net.send_event("shift_use",JSON.stringify([game.chapter,action,value]))

func resolve(id: int, action: String, value: String) -> void:
	if finished or cleared or not authority() or world == null: return
	var key := str(id)
	if action == "exit":
		if status.has(key) and status[key] != "down":
			status.erase(key)
			publish("")
		return
	if status.has(key): return
	if action == "assist":
		var peer := int(value)
		if peer == id or not position_of(peer).is_finite() or not nearby(id,position_of(peer)+Vector3.UP,2.6): return
		if status.get(value,"") == "down":
			status.erase(value)
			if hunter != null: hunter.rescue_window(self)
			publish("队友已被救起，快离开这里。")
		elif shield == id and not status.has(value):
			shield = peer
			publish("护身符已交接。")
		return
	if action == "file":
		if not world.flags.has("archive_open") or not world.equipment.inside(position_of(id)): return
		collect()
		publish("找到了失踪者的底片。打开线索板查看。")
		return
	if action == "unlock":
		if not world.flags.has("circuit") or world.flags.has("archive_open"): return
		if not nearby(id,world.equipment.units.unit_3.pos,2.9): return
		if value != world.equipment.CODES[game.chapter]: return
		shield = id
		unseal()
		publish("保险柜已打开。护身符可抵挡一次袭击，对准队友可转交。")
		return
	if action != "unit": return
	var unit: Dictionary = world.equipment.units.get(value,world.equipment.beds.get(value,{}))
	if unit.is_empty(): return
	if not nearby(id,unit.pos,2.9): return
	if unit.unit in ["locker","bed"]:
		if value in status.values(): return
		status[key] = value
		publish("")
	elif unit.unit in ["west","east"]:
		breaker(id,unit.unit)

func reset_breaker(reason: String = "") -> void:
	if first.is_empty() and remaining <= 0.0 and breaker_deadline == 0:
		return
	first = ""
	operator = 0
	remaining = 0.0
	breaker_deadline = 0
	breaker_team = false
	if world != null: world.equipment.refresh(world.flags, first)
	if not reason.is_empty(): publish(reason)

func breaker(id: int, side: String) -> void:
	if world.flags.has("circuit"):
		publish("配电正常，监控已恢复。")
		return
	var team: bool = online() and game.member_ids.size() > 1
	# 有人倒地时先救援，不进入合闸流程。
	if team:
		for key in status.keys():
			if status[key] == "down" and key != str(id):
				publish("有队友倒地，先靠近救援，再合闸。")
				return
	if first.is_empty():
		first = side
		operator = id
		breaker_team = team
		remaining = BREAKER_SECONDS if team else -1.0
		breaker_deadline = Time.get_ticks_msec() + int(BREAKER_SECONDS * 1000) if team else 0
		var next := "东路" if side == "west" else "西路"
		publish(("席位 %d 已合上%s，请另一名队员在 12 秒内合上%s" % [id, "西路" if side == "west" else "东路", next]) if team else ("保险丝已锁定，还需合上" + next))
		return
	if first == side:
		# 同侧重复操作不续时、不重置倒计时。
		var left := int(ceil(maxf(0.0, float(breaker_deadline - Time.get_ticks_msec()) * 0.001))) if team else 0
		publish("同一侧已经锁定，请在%s内由另一名队员合上另一侧。" % (str(left) + " 秒" if team else "当前"))
		return
	if team and operator == id:
		publish("另一组闸刀需要队友操作。")
		return
	first = ""
	operator = 0
	remaining = 0.0
	breaker_deadline = 0
	breaker_team = false
	world.flags.circuit = true
	publish("两路合闸。监控台已通电，切换镜头查看保险柜密码。")

func collect() -> void:
	if world.flags.has("secret_file"): return
	world.flags.secret_file = true
	var text := "底片上的候诊区挤满了没有影子的人。墙上的钟停在三点。" if game.chapter == 0 else "底片里有两张一模一样的病床。仔细看，右边床下露出了一只握着手电的手。"
	game.journal_entries.append({"title":world.building_name + " · 失踪者底片","text":text})
	game.clue_label.text = "线索 %02d" % game.journal_entries.size()
	game._update_journal()
	game.audio.at("drawer",world.equipment.VAULT)
	var drawer: Node3D = world.equipment.drawer
	drawer.set_meta("opening",true)
	var slide := drawer.create_tween()
	slide.tween_property(drawer,"position:z",0.38,0.38)
	slide.tween_callback(drawer.remove_meta.bind("opening"))

func unseal() -> void:
	if world.flags.has("archive_open"): return
	world.flags.archive_open = true
	var entry: Array = Archive[game.chapter]
	game.journal_entries.append({"title":entry[0],"text":entry[1]})
	game.clue_label.text = "线索 %02d" % game.journal_entries.size()
	game._update_journal()
	game.audio.at("drawer",world.equipment.units.unit_3.pos)

func snapshot() -> Dictionary:
	return {"ch":game.chapter,"seq":game.state_seq,"first":first,"operator":operator,"time":remaining,
		"deadline":breaker_deadline,"bteam":breaker_team,
		"power":world.flags.has("circuit"),"file":world.flags.has("secret_file"),"open":world.flags.has("archive_open"),
		"status":status.duplicate(),"shield":shield,"finished":finished,"intensity":intensity,
		"case":case_seed,
		"hunt":"" if hunter == null else hunter.state,
		"haunt":director != null and director.double != null}

func publish(message: String) -> void:
	game.state_seq += 1
	var state := snapshot()
	state.message = message
	if online() and game.member_ids.size() > 1: game.net.send_event("shift_state",JSON.stringify(state))
	apply(state)
	game._save_now()

func apply(data: Dictionary) -> void:
	if world == null or int(data.get("ch",-1)) != game.chapter: return
	if int(data.get("seq", -1)) < game.last_state_seq: return
	game.last_state_seq = maxi(game.last_state_seq, int(data.get("seq", -1)))
	# 1.32 P2：答案必须随房主快照下发，重连/迟到加入/续玩后保持不变。
	var cs: int = int(data.get("case", 0))
	if cs > 0 and cs != case_seed: set_case(cs)
	first = data.first
	operator = int(data.operator)
	remaining = float(data.time)
	breaker_deadline = int(data.get("deadline", 0))
	breaker_team = bool(data.get("bteam", false))
	intensity = clampi(int(data.intensity),0,2)
	finished = data.finished
	status = data.status.duplicate()
	shield = int(data.shield)
	if data.power: world.flags.circuit = true
	if data.open: unseal()
	if data.get("file",false): collect()
	world.equipment.refresh(world.flags,first)
	var message: String = data.get("message","")
	if not message.is_empty(): game._show_subtitle(message,4.5)
	update_cover()

func catch_player(id: int) -> void:
	if not authority() or status.has(str(id)) or finished: return
	if shield == id:
		shield = 0
		publish("护身符烧成了灰。趁她消失，快走！")
		return
	status[str(id)] = "down"
	check_team()
	publish("有人倒下了！靠近队友，瞄准身体进行救援。")

func check_team() -> void:
	var members: Array = []
	if online():
		for c in game.member_ids:
			var seat: int = int(game.seat_of(int(c))) if game.net.is_host else int(c)
			if seat > 0: members.append(seat)
	else:
		members.append(me())
	if members.is_empty(): return
	for id in members:
		if status.get(str(id),"") != "down": return
	finished = true

func departed(id: int) -> void:
	if world == null or not online() or not authority() or finished or cleared: return
	status.erase(str(id))
	if operator == id:
		first = ""
		remaining = 0
	if shield == id: shield = me()
	check_team()
	publish("队员已离开。")

func blocked() -> bool:
	return finished or status.has(str(me()))

func _exit_cover() -> void:
	if finished: game.back_to_menu(false)
	else: request("exit","")

func _restore_view() -> void:
	cover.hide()
	if game.player != null:
		game.player.camera.transform = original_eye
		game.player.legs.show()
		if game.hands_rect != null: game.hands_rect.show()

func update_cover() -> void:
	for id in game.remote_players:
		var state: String = status.get(str(id),"")
		var node: Node3D = game.remote_players[id]
		node.visible = state.is_empty() or state == "down"
		node.rotation.z = PI * 0.48 if state == "down" else 0.0
		node.get_node("Torch").visible = state.is_empty() and game.remote_targets.get(id,{}).get("flash",false)
	if not blocked():
		if cover.visible:
			_restore_view()
			game.player.input_enabled = true
			game.player.mouse_capture()
		return
	if console.visible: console.close()
	if game.phone: game.deck.release_all()
	game.doc_panel.hide()
	game.journal_panel.hide()
	game.pause_panel.hide()
	game.prompt_bg.hide()
	game.focus_ring.hide()
	game.player.set_flash(false)
	game.player.input_enabled = false
	game.player.release_mouse()
	if not cover.visible: original_eye = game.player.camera.transform
	cover.show()
	game.player.legs.hide()
	if game.hands_rect != null: game.hands_rect.hide()
	var spot: String = status.get(str(me()),"")
	var down := spot == "down"
	var camera: Camera3D = game.player.camera
	if world.equipment.units.has(spot):
		var unit: Dictionary = world.equipment.units[spot]
		camera.global_position = unit.pos + unit.node.basis.z * 0.04 + Vector3.UP * 0.32
		camera.rotation = Vector3(-0.08,unit.node.rotation.y+PI,0)
	elif world.equipment.beds.has(spot):
		camera.global_position = world.equipment.beds[spot].pos - Vector3(0,0.23,0.51)
		camera.rotation = Vector3(0.04,PI,0)
	elif down:
		camera.position.y = 0.42
		camera.rotation.z = 0.24
	hint.text = "倒地 · 等待队友靠近并调查救援" if down else "屏住呼吸，听脚步声。"
	leave.visible = not down or finished
	leave.text = "返回主菜单" if finished else "离开更衣柜"
	if not finished and world.equipment.beds.has(spot): leave.text = "爬出床底"
	if finished: hint.text = "夜班中断 · 无人生还"

func receive(sender: int, kind: String, text: String) -> void:
	if text.length() > 2048: return
	if kind != "shift_use" and sender != 1: return
	var data = JSON.parse_string(text)
	if kind == "shift_state" and data is Dictionary:
		if game.loading_busy: pending = data
		elif game.in_game: apply(data)
		return
	if world == null or not game.in_game or game.loading_busy: return
	if not data is Array or data.size() < 3 or not data[0] is float or int(data[0]) != game.chapter: return
	if kind == "shift_haunt": director.play(data,self)
	if kind == "shift_hunt" and not authority(): hunter.receive(data)
	# main._net_event 已把连接 id 归一化为稳定席位，此处直接按席位处理。
	if kind == "shift_use" and authority() and data[1] is String and data[2] is String:
		resolve(sender,data[1],data[2])

func tick(delta: float) -> void:
	if world == null or cleared or game.loading_busy or game._transitioning: return
	if not pending.is_empty():
		apply(pending)
		pending = {}
	if finished or (not online() and (game.pause_panel.visible or game.doc_panel.visible or game.journal_panel.visible or console.visible)): return
	director.tick(delta,self)
	hunter.tick(delta,self)
	if authority() and remaining > 0:
		remaining = maxf(0.0, float(breaker_deadline - Time.get_ticks_msec()) * 0.001)
		if remaining <= 0:
			reset_breaker("12 秒超时，闸刀弹回。两人分别就位后再合闸。")
