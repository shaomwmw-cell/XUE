extends SceneTree

# 1.29 P0-01 第二项：多人（2/4 席位）两章完整通关与统一结算验收。
# 由不同席位通过 main._net_interact 发起每一步交互（不同玩家取钥匙、开门），
# 复用 clear_test 的目标链 / 站位 BFS / 准星提示校验，最后核对：
#   每端只结算一次、无人留在旧场景、线索无丢失或重复、倒地/躲藏队友不卡住统一结算。
const STEP := 0.4
const X0 := -34.0
const Z0 := -24.0
const NX := 170
const NZ := 125

var scene
var w
var p
var fails := 0
var here: Vector3
var net
var slots := 4
var conns: Array = []
var seat_log: Array = []
var w0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func free_grid() -> Array:
	var g := []
	for i in NX:
		var col := []
		for j in NZ:
			var x := X0 + float(i) * STEP
			var z := Z0 + float(j) * STEP
			var ok := true
			for d in [Vector2.ZERO, Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
				if w.is_blocked(x + d.x, z + d.y): ok = false; break
			col.append(ok)
		g.append(col)
	# 关着但可以打开/已解锁的门：寻路允许穿过门洞（到门前再按解锁交互，不写任务标记）。
	for d in w.doors.values():
		var need: String = str(d.get("need", ""))
		if d.open or need == "" or w.collected.has(need):
			var ci := idx(float(d.pos.x), X0)
			var cj := idx(float(d.pos.z), Z0)
			var cells: Array[Vector2i] = []
			if str(d.get("axis", "")) == "v":
				cells = [Vector2i(ci - 1, cj), Vector2i(ci, cj), Vector2i(ci + 1, cj)]
			else:
				cells = [Vector2i(ci, cj - 1), Vector2i(ci, cj), Vector2i(ci, cj + 1)]
			for c in cells:
				if c.x >= 0 and c.y >= 0 and c.x < NX and c.y < NZ:
					g[c.x][c.y] = true
	return g

func idx(v: float, origin: float) -> int:
	return int(round((v - origin) / STEP))

func reachable(g: Array, to: Vector3, diag := false) -> bool:
	var si := idx(here.x, X0); var sj := idx(here.z, Z0)
	var ti := idx(to.x, X0); var tj := idx(to.z, Z0)
	if diag: print("  DIAG here=(%.2f,%.2f) grid=(%d,%d) start_free=%s target=(%.2f,%.2f) grid=(%d,%d)" % [here.x, here.z, si, sj, str(g[si][sj]), to.x, to.z, ti, tj])
	if si < 1 or sj < 1 or si >= NX - 1 or sj >= NZ - 1: return false
	if ti < 1 or tj < 1 or ti >= NX - 1 or tj >= NZ - 1: return false
	var seen := {}
	var q: Array[Vector2i] = [Vector2i(si, sj)]
	seen[Vector2i(si, sj)] = true
	var head := 0
	while head < q.size():
		var cur: Vector2i = q[head]; head += 1
		if absi(cur.x - ti) <= 1 and absi(cur.y - tj) <= 1: return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + d
			if n.x < 1 or n.y < 1 or n.x >= NX - 1 or n.y >= NZ - 1 or seen.has(n): continue
			if not g[n.x][n.y]: continue
			seen[n] = true
			q.append(n)
	if diag:
		print("  DIAG visited=", seen.size())
		var xs := []; var zs := []
		for k in seen: xs.append(k.x); zs.append(k.y)
		print("  DIAG bbox grid x=", xs.min(), "..", xs.max(), " z=", zs.min(), "..", zs.max())
	return false

func blocked_around(o: Vector3) -> bool:
	for d in [Vector2.ZERO, Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
		if w.is_blocked(o.x + d.x, o.z + d.y): return true
	return false

func stations(target: Vector3, expected: String) -> Array:
	var out: Array = []
	for r in [0.85, 1.15, 1.5, 1.85, 2.15]:
		for i in 36:
			var a := TAU * float(i) / 36.0
			var o := Vector3(target.x + cos(a) * r, 0.0, target.z + sin(a) * r)
			if blocked_around(o): continue
			var dir := (target - (o + Vector3.UP * 1.66)).normalized()
			var prompt: String = w.get_prompt(o, dir, 1.66)
			var hit := (prompt == expected) if expected != "UNLOCK" else prompt.begins_with("解锁")
			if hit: out.append({"o": o, "dir": dir, "prompt": prompt})
	return out

func step(id: String, kind: String, sender: int) -> bool:
	var target: Vector3
	var expected: String
	if kind == "item":
		var it: Dictionary = {}
		for e in w.interactables:
			if e.id == id: it = e
		if it.is_empty(): check(false, id + " 交互物不存在"); return false
		target = it.pos; expected = it.hint
	else:
		if not w.doors.has(id): check(false, id + " 门不存在"); return false
		target = w.doors[id].pos; expected = "UNLOCK"
	var g := free_grid()
	var all := stations(target, expected)
	if all.is_empty(): check(false, id + " 找不到合法站位/准星提示"); return false
	var s: Dictionary = {}
	for cand in all:
		if reachable(g, cand.o): s = cand; break
	if s.is_empty():
		check(false, id + " 站位不可达（候选 " + str(all.size()) + " 个，均不可达）")
		reachable(g, all[0].o, true)
		for cand in all: print("  CAND (%.2f, %.2f)" % [cand.o.x, cand.o.z])
		return false
	var o: Vector3 = s.o
	check(true, id + " 站位可达 · 提示「" + s.prompt + "」")
	here = o
	p.global_position = o
	var before: int = w.journal.size()
	# 由指定席位（连接 id）发起联机交互：main._net_interact 会标记 net_remote_event 并转交 world.interact。
	scene._net_interact(sender, o, s.dir, 1.66)
	seat_log.append(scene.seat_of(sender))
	if kind == "item":
		var got: bool = w.collected.has(id) or w.flags.has(id) or w.journal.size() > before
		check(got, id + " 交互生效")
		return got
	else:
		var d: Dictionary = w.doors[id]
		check(d.get("opening", false) or d.open, id + " 门开始开启")
		# 手机端 30fps 上限 + 开局低帧率时，固定 0.85s 不足让 access.tick 累计到
		# OPEN_SECONDS=0.69；按真实时间轮询状态。--main-pack 从导出包启动时
		# 开局仅 2~8 fps，故给到 6s（游戏逻辑本身不变）。
		var deadline := Time.get_ticks_msec() + 6000
		while Time.get_ticks_msec() < deadline and not d.open:
			await process_frame
		check(d.open, id + " 门已完全打开")
		return d.open

# 住院楼目标链：与 chapter2_world.gd::chapter_goal 一一对应
const C1_GOALS := {
	"nurse_log": "去护士站翻看交班本",
	"ward_key": "取下护士站墙上的 307 钥匙",
	"w307": "打开走廊北侧的 307 病房",
	"duty_key": "在 307 病房床头柜找后廊钥匙",
	"gate": "到走廊东端，用值班钥匙开后廊铁门",
}

func c1_goal_check(id: String) -> void:
	var want: String = str(C1_GOALS.get(id, ""))
	var got: String = w.chapter_goal(w.collected)
	check(got == want, "住院楼目标链「%s」=「%s」" % [id, got])
	var target: Vector3
	if id == "w307" or id == "gate":
		target = w.doors[id]["pos"]
	else:
		var tp: Vector3 = Vector3.ZERO
		for e in w.interactables:
			if e.id == id and not e.taken:
				tp = e.pos; break
		target = tp
	var guide: Dictionary = w.guide_target()
	check(not guide.is_empty() and Vector2(guide.pos.x - target.x, guide.pos.z - target.z).length() < 0.8,
		"引导微光指向「%s」" % id)

func make_script(text: String) -> GDScript:
	var g := GDScript.new()
	g.source_code = text
	g.reload()
	return g

func count_done() -> int:
	var n := 0
	for e in net.sent:
		if str(e[0]) == "chapter" and str(e[1]) == "done": n += 1
	return n

func run() -> void:
	var args := OS.get_cmdline_user_args()
	slots = clampi(int(args[0]) if not args.is_empty() else 4, 2, 4)
	scene = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var fake := make_script("""
extends Node
var active := true
var is_host := true
var my_id := 1
var room_code := "SETTLE"
var mode := "direct"
var direct_addr := "127.0.0.1"
var selected_chapter := 0
var sent: Array = []
func send_event(kind: String, text: String) -> void:
	sent.append([kind, text])
func send_cmd(_a: String, _b: String) -> void:
	pass
func send_state_to(_id: int, _ch: int, _d: Dictionary) -> void:
	pass
func send_pose(_p: Vector3, _yaw: float, _pitch: float, _flash: bool, _crouch: bool, _skin: String = "default", _airborne: bool = false) -> void:
	pass
func close() -> void:
	pass
""")
	net = Node.new(); net.set_script(fake)
	scene.net = net
	scene.seat_by_conn = {1: 1, 1002: 2, 1003: 3, 1004: 4}
	scene.conn_by_seat = {1: 1, 2: 1002, 3: 1003, 4: 1004}
	conns = [1, 1002, 1003, 1004].slice(0, slots)
	scene.member_ids = conns.duplicate()
	scene.state_seq = 0; scene.last_state_seq = -1
	scene.start_game(0)
	w0 = scene.world
	w = scene.world
	p = scene.player
	await process_frame
	p.input_enabled = false
	here = p.global_position
	check(w.interactables.size() > 0 and w.doors.size() > 0, "世界构建完成，交互物 " + str(w.interactables.size()) + " / 门 " + str(w.doors.size()))
	check(not w.doors.back_corridor.open, "初始后廊铁门为锁闭")

	# 1.12 交互门槛：开挂号处门 → 读旧挂号簿 → 药房钥匙出现；进药房 → 读配药单 → 值班室钥匙可拿。
	var chain := [
		["west_key", "item"], ["west", "door"], ["register", "item"],
		["rx_key", "item"], ["rx", "door"], ["rx_order", "item"],
		["duty_key", "item"], ["duty_east", "door"],
		["badge", "item"], ["back_corridor", "door"]
	]
	var ci := 0
	for c in chain:
		var sender: int = int(conns[ci % slots]); ci += 1
		var ok: bool = await step(c[0], c[1], sender)
		if not ok: break
	check(seat_log.size() >= 8, "序章由多个席位分步操作（%d 步）" % seat_log.size())

	check(w.collected.has("badge"), "已持有保安门禁卡")
	check(w.doors.back_corridor.open, "后廊铁门已开启（通关条件）")
	# 1.14：序章通关不再停在结算页，自动过加载页进入第一章 · 住院楼（无需重开游戏）
	var saw_loading := false
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline and not (scene.chapter == 1 and scene.in_game and not scene._transitioning and scene.world != null and scene.world.has_method("chapter_goal")):
		if scene.loading_busy or (scene.loading != null and scene.loading.active):
			saw_loading = true
		await process_frame
	check(scene.chapter == 1, "序章通关后自动切到第一章 chapter=%d" % scene.chapter)
	check(scene.world != null and scene.world.has_method("chapter_goal"), "世界已切到住院楼")
	check(scene.player != null and scene.player.global_position.distance_to(scene.world.spawn_pos) < 0.3, "玩家已出生在住院楼走廊")
	check(scene.journal_entries.size() >= 1, "上一章线索板带入新章节（%d 条）" % scene.journal_entries.size())
	check(saw_loading, "切章经过了加载页过场")
	check(scene.world != w0, "跨章后世界已更换，无人留在旧场景")
	check(scene._net_pending_join.is_empty() and scene.pending_interactions.is_empty(), "无残留待入房/待应用交互")

	# ---- 第一章 · 住院楼：按 chapter_goal 目标链从上一站找路走到最终结算 ----
	w = scene.world
	p = scene.player
	p.input_enabled = false
	here = p.global_position
	check(w.chapter_goal(w.collected) == C1_GOALS["nurse_log"], "住院楼初始目标 = 去护士站翻看交班本")
	check(not w.doors["gate"].open and not w.doors["w307"].open, "住院楼 307 与后廊铁门初始均锁闭")
	var c1_chain := [
		["nurse_log", "item"], ["ward_key", "item"], ["w307", "door"],
		["duty_key", "item"], ["gate", "door"]
	]
	for c in c1_chain:
		c1_goal_check(str(c[0]))
		var sender2: int = int(conns[ci % slots]); ci += 1
		var ok: bool = await step(str(c[0]), str(c[1]), sender2)
		if not ok: break
		await process_frame

	check(w.flags.has("nurse_log"), "交班本已读（flags.nurse_log）")
	check(w.collected.has("ward_key"), "已持有 307 钥匙")
	check(w.doors["w307"].open, "307 病房门已完全打开")
	check(w.collected.has("duty_key"), "已持有后廊值班钥匙")
	check(w.doors["gate"].open, "后廊铁门已完全打开（第一章通关条件）")
	check(w.chapter_goal(w.collected) == "", "住院楼目标链全部完成")
	# 结算：main._on_clear 在开门后 1.2s 弹出「第一章完成」档案页，并标记 shift.cleared
	# 开门瞬间会先弹「后廊铁门 · 已开启」说明页，_on_clear 1.2s 后才覆盖成结算标题。
	var settle_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < settle_deadline and scene.doc_title.text != "第一章完成":
		await process_frame
	check(scene.doc_panel.visible, "第一章结算面板已弹出")
	check(scene.shift.cleared, "夜班完成状态 shift.cleared=true")
	check(scene.doc_title.text == "第一章完成", "结算标题「%s」" % scene.doc_title.text)
	check(scene.doc_body.text.contains("本次收集线索"), "结算正文含线索统计")
	check(scene.chapter == 1 and scene.in_game, "结算仍停留在第一章、未误切章")
	check(not scene.player.input_enabled, "结算时玩家输入已冻结")
	check(scene.journal_entries.size() >= 2, "两章线索板累计 %d 条" % scene.journal_entries.size())
	# ---- 01 第二项：多人结算一致性 ----
	var seats_used := {}
	for s3 in seat_log: seats_used[int(s3)] = true
	check(seats_used.size() >= 2 and seats_used.size() <= slots,
		"两章由 %d 个不同席位共同完成（目标链未由单人包办）" % seats_used.size())
	check(count_done() == 1, "房主只广播一次 chapter=done（每端只结算一次）")
	check(scene.shift.cleared and not scene.shift.finished, "统一结算后 cleared=true 且非团灭")
	# 跨章存在同名说明页（如「后廊铁门 · 已开启」），但正文不同，按 title+text 判重。
	var keys := {}
	for e in scene.journal_entries:
		var k := str(e.get("title", "")) + "|" + str(e.get("text", ""))
		if keys.has(k): print("  DUP CLUE ", str(e.get("title", "")))
		keys[k] = true
	check(keys.size() == scene.journal_entries.size(), "线索板无重复线索（%d 条 / %d 个唯一条目）" % [scene.journal_entries.size(), keys.size()])
	check(scene.journal_entries.size() == 12, "两章线索无丢失（12 条，与单人主线基线一致，实际 %d 条）" % scene.journal_entries.size())
	check(scene.chapter == 1 and scene.in_game and scene.world != null, "结算时所有人仍在同一章节场景")

	# 客端重复收到 done：不重复结算、不重复弹页
	net.is_host = false
	scene._net_follow_chapter("done")
	await create_timer(1.4).timeout
	scene._net_follow_chapter("done")
	await create_timer(1.4).timeout
	check(count_done() == 1 and scene.doc_title.text == "第一章完成" and scene.doc_panel.visible,
		"客端重复收到 done 仍只显示一次结算，不重复广播")
	net.is_host = true
	# 倒地/躲藏席位不能开门，但队友完成 gate 后统一结算能清空其状态
	scene.shift.status.clear()
	scene.shift.status["3"] = "down"
	scene.shift.status["2"] = "unit_0"
	var before_flags: int = scene.world.flags.size()
	scene._net_interact(1003, here, Vector3.FORWARD, 1.66)
	check(scene.world.flags.size() == before_flags, "倒地队友的交互被拒绝（需先救援）")
	scene.shift.complete()
	check(scene.shift.status.is_empty(), "统一结算清空倒地/躲藏状态，救援要求随结算消解")

	print("SETTLEMENT_DONE slots=", slots, " journal=", scene.journal_entries.size(), " cleared=", scene.shift.cleared, " seats=", seats_used.size())
	scene.back_to_menu(false)
	scene.queue_free()
	await create_timer(0.15).timeout
	print("FAILURES=", fails)
	quit(1 if fails > 0 else 0)
