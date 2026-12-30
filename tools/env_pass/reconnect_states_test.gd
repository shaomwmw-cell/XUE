extends SceneTree
# 1.29 P0-02 第三项（PC 自动化部分）：倒地 / 躲藏 / 持符 / 追逐 / 跨章加载时
# 断线 5 秒再进，逐端比对席位、门锁、物品和追逐阶段；断线不能复活、护身符不复制、
# 旁人不能占用保留席位、超过保留时间只转交一次。真机异地复测仍需实机完成。
var scene
var net
var wstub
var hstub
var dstub
var fails := 0
var token2 := ""

func ck(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func make_script(src: String) -> GDScript:
	var g := GDScript.new(); g.source_code = src; g.reload(); return g

func last_bind() -> Dictionary:
	for i in range(net.sent.size() - 1, -1, -1):
		if str(net.sent[i][0]) == "seat_bind":
			var d = JSON.parse_string(str(net.sent[i][1]))
			if d is Dictionary: return d
	return {}

func setup_state(kind: String) -> void:
	scene.seat_by_conn = {1: 1, 1002: 2, 1003: 3, 1004: 4}
	scene.conn_by_seat = {1: 1, 2: 1002, 3: 1003, 4: 1004}
	scene.seat_tokens.clear(); scene.seat_reserved.clear(); scene.seat_departed.clear()
	scene.member_ids = [1, 1002, 1003, 1004]
	scene.in_game = true; scene.loading_busy = false; scene.chapter = 0
	scene.state_seq = 7; scene.last_state_seq = 7; scene.my_seat = 1; scene.my_token = ""
	scene._net_pending_join.clear(); scene._net_pending_state.clear(); scene.pending_interactions.clear()
	scene.shift.status.clear(); scene.shift.shield = 0; scene.shift.finished = false; scene.shift.cleared = false
	scene.shift.first = ""; scene.shift.operator = 0; scene.shift.remaining = 0.0
	scene.shift.breaker_deadline = 0; scene.shift.breaker_team = false; scene.shift.intensity = 0
	wstub.flags = {"circuit": true, "secret_file": true}
	scene.shift.world = wstub
	hstub.state = "sleep"
	dstub.double = null
	scene.shift.hunter = hstub
	scene.shift.director = dstub
	if kind == "倒地": scene.shift.status["2"] = "down"
	elif kind == "躲藏": scene.shift.status["2"] = "unit_0"
	elif kind == "持符": scene.shift.shield = 2
	elif kind == "追逐": hstub.state = "chase"; scene.shift.intensity = 2
	elif kind == "跨章加载": scene.loading_busy = true
	# 房主为该席位补发凭据（模拟正常入房时下发的短期凭据）
	scene.seat_tokens[2] = "tok-2-" + kind
	token2 = str(scene.seat_tokens[2])

func snap() -> Dictionary:
	return scene.shift.snapshot()

func run() -> void:
	scene = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var fake := make_script('''
extends Node
var active := true
var is_host := true
var room_code := "TEST99"
var mode := "direct"
var direct_addr := "127.0.0.1"
var selected_chapter := 0
var my_id := 1
var sent: Array = []
func send_event(kind: String, text: String) -> void:
	sent.append([kind, text])
func send_cmd(_a: String, _b: String) -> void:
	pass
func send_state_to(_id: int, _ch: int, _d: Dictionary) -> void:
	pass
''')
	net = Node.new(); net.set_script(fake); scene.net = net
	wstub = Node3D.new()
	wstub.set_script(make_script('''
extends Node3D
var flags := {}
var equipment: Node
'''))
	var eq := Node.new()
	eq.set_script(make_script('''
extends Node
func refresh(_f: Dictionary, _s: String = "") -> void:
	pass
'''))
	wstub.add_child(eq); wstub.equipment = eq
	hstub = Node.new()
	hstub.set_script(make_script('''
extends Node
var state := "sleep"
func tick(_d: float, _s: Variant) -> void:
	pass
func repel() -> void:
	pass
func dispose() -> void:
	pass
'''))
	dstub = Node.new()
	dstub.set_script(make_script('''
extends Node
var double = null
var seen_eids := {}
func tick(_d: float, _s: Variant) -> void:
	pass
func dispose() -> void:
	pass
'''))

	for kind in ["倒地", "躲藏", "持符", "追逐", "跨章加载"]:
		setup_state(kind)
		var before := snap()
		# 断线：连接 1002（席位 2）离线
		scene._net_members("TEST99", [1, 1003, 1004], true)
		ck(int(scene.seat_reserved.get(2, 0)) > Time.get_ticks_msec(), kind + "：断线后席位 2 进入 30 秒保留")
		ck(scene.seat_of(1002) == 0 and scene.seat_of(2002) == 0, kind + "：旧连接解绑，新连接尚未绑定")
		var mid := snap()
		ck(str(mid.get("status", {}).get("2", "")) == str(before.get("status", {}).get("2", "")) and int(mid.get("shield", -1)) == int(before.get("shield", -1)),
			kind + "：断线不复活、护身符不复制（status/shield 与断线前一致）")
		ck(str(mid.get("hunt", "")) == str(before.get("hunt", "")), kind + "：追逐阶段未因断线改变")
		# 5 秒后重连前，旁人不能占用保留席位
		await create_timer(5.0).timeout
		net.sent.clear()
		scene._net_event(3001, "rejoin", "")
		ck(int(last_bind().get("seat", 0)) != 2, kind + "：保留期内旁人无法占用席位 2")
		# 持短期凭据重连
		scene._net_event(2002, "rejoin", token2)
		ck(scene.seat_of(2002) == 2 and int(scene.seat_reserved.get(2, 0)) == 0,
			kind + "：5 秒后凭凭据绑回原席位 2，保留取消")
		var after := snap()
		ck(str(after.get("status", {}).get("2", "")) == str(before.get("status", {}).get("2", "")) and int(after.get("shield", -1)) == int(before.get("shield", -1)),
			kind + "：重连后倒地/躲藏/护身符归属不变")
		ck(str(after.get("hunt", "")) == str(before.get("hunt", "")) and int(after.get("intensity", -1)) == int(before.get("intensity", -1)),
			kind + "：重连后追逐阶段与强度一致")
		ck(bool(after.get("power", false)) == bool(before.get("power", false)) and bool(after.get("file", false)) == bool(before.get("file", false)),
			kind + "：门锁/密档物品状态与断线前一致")
		# 逐端比对：把房主快照应用到客端视图，序号不得回退
		var seq := int(after.get("seq", -1))
		scene.last_state_seq = seq
		scene._net_apply_restore_state({"seq": seq - 1, "journal_entries": []})
		ck(scene.last_state_seq == seq, kind + "：旧序号快照被丢弃，状态序号不回退")
		if kind == "跨章加载":
			scene._net_state(0, {"seq": seq, "journal_entries": []})
			ck(not scene._net_pending_state.is_empty(), "跨章加载：重连快照排队，待加载完成后应用")
			scene.loading_busy = false

	# 超过保留时间：只执行一次转交，凭据作废，旁人可占用
	setup_state("持符")
	scene.shift.shield = 2
	scene._net_members("TEST99", [1, 1003, 1004], true)
	scene.seat_reserved[2] = Time.get_ticks_msec() - 1
	scene._tick_seats()
	ck(not scene.seat_reserved.has(2) and not scene.seat_tokens.has(2), "超过 30 秒：席位释放且凭据作废")
	ck(scene.shift.shield == 1 and bool(scene.seat_departed.get(2, false)), "超时只执行一次护身符转交")
	scene.shift.shield = 4
	scene._tick_seats()
	ck(scene.shift.shield == 4, "重复 tick 不二次转交（护身符不复制）")
	net.sent.clear()
	scene._net_event(4001, "rejoin", "")
	ck(int(last_bind().get("seat", 0)) == 2, "超时释放后新玩家可占用席位 2")

	print("RECONNECT_STATES_FAILURES=", fails)
	quit(1 if fails > 0 else 0)
