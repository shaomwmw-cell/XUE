extends SceneTree

# 1.29 P0-01 第二项（单人部分）：取钥匙后退出、从存档续玩、续玩后继续通关只结算一次。
# 复用 clear_test 的目标链 / 站位 BFS / 准星提示校验，不写任务标记。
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

func step(id: String, kind: String) -> bool:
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
	w.interact(o, s.dir, 1.66)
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
		if not d.open:
			print("  DIAG process_mode=", w.process_mode, " visible=", w.visible, " opening=", d.get("opening", "?"), " elapsed=", d.get("elapsed", "?"), " gates=", w.access.gates.size())
			for gg in w.access.gates:
				if bool(gg.get("opening", false)): print("  DIAG gate opening id=", gg.get("id", ""), " elapsed=", gg.get("elapsed", 0.0))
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

func run() -> void:
	scene = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._clear_save()
	scene.start_game(0)
	w = scene.world
	p = scene.player
	await process_frame
	p.input_enabled = false
	here = p.global_position
	check(w.interactables.size() > 0 and w.doors.size() > 0, "世界构建完成")

	# ---- 取钥匙后退出：走目标链前三步 ----
	var early := [["west_key", "item"], ["west", "door"], ["register", "item"]]
	for c in early:
		var ok: bool = await step(c[0], c[1])
		if not ok: break
	check(w.collected.has("west_key"), "已取到挂号处钥匙")
	check(w.doors.west.open, "已开启药房侧门")
	var clues_before: int = scene.journal_entries.size()
	check(clues_before > 0, "退出前线索板已有 %d 条" % clues_before)
	var pos_before: Vector3 = p.global_position
	scene._save_now()
	check(FileAccess.file_exists(scene.SAVE_PATH) and scene.has_save, "退出前写入单人存档")
	scene.back_to_menu(false)
	check(not scene.in_game and scene.menu.visible, "已退出到主菜单")
	check(scene.has_save and scene.start_button.text.contains("继续夜班"), "主菜单显示继续夜班入口")

	# ---- 从存档续玩 ----
	await scene._continue_saved()
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline and not (scene.in_game and not scene.loading_busy and scene.chapter == 0):
		await process_frame
	check(scene.in_game and scene.chapter == 0, "续玩回到门诊楼")
	w = scene.world; p = scene.player
	p.input_enabled = false
	check(w.collected.has("west_key"), "续玩后仍持有挂号处钥匙")
	check(w.doors.west.open, "续玩后药房侧门仍开启")
	check(scene.journal_entries.size() == clues_before, "续玩线索无丢失或重复（%d 条）" % scene.journal_entries.size())
	check(p.global_position.distance_to(pos_before) < 1.0, "续玩恢复到原站位")
	here = p.global_position

	# ---- 续玩后继续走完序章 ----
	var rest := [["rx_key", "item"], ["rx", "door"], ["rx_order", "item"],
		["duty_key", "item"], ["duty_east", "door"], ["badge", "item"], ["back_corridor", "door"]]
	for c in rest:
		var ok2: bool = await step(c[0], c[1])
		if not ok2: break
	check(w.doors.back_corridor.open, "续玩后序章仍可通关")
	var switch_deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < switch_deadline and not (scene.chapter == 1 and scene.in_game and not scene._transitioning and scene.world != null and scene.world.has_method("chapter_goal")):
		await process_frame
	check(scene.chapter == 1, "续玩后序章通关自动切到第一章")

	# ---- 住院楼目标链与统一结算 ----
	w = scene.world; p = scene.player
	p.input_enabled = false
	here = p.global_position
	var c1_chain := [["nurse_log", "item"], ["ward_key", "item"], ["w307", "door"],
		["duty_key", "item"], ["gate", "door"]]
	for c in c1_chain:
		c1_goal_check(str(c[0]))
		var ok3: bool = await step(str(c[0]), str(c[1]))
		if not ok3: break
		await process_frame
	check(w.doors.gate.open, "后廊铁门已开启")
	var settle_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < settle_deadline and scene.doc_title.text != "第一章完成":
		await process_frame
	check(scene.doc_panel.visible and scene.doc_title.text == "第一章完成", "续玩后仍正常弹出结算面板")
	check(scene.shift.cleared, "夜班完成状态 cleared=true")
	check(scene.journal_entries.size() == 12, "全程线索 12 条，与完整通关基线一致（实际 %d 条）" % scene.journal_entries.size())
	print("CONTINUE_DONE journal=", scene.journal_entries.size(), " cleared=", scene.shift.cleared)
	scene.back_to_menu(false)
	scene.queue_free()
	await create_timer(0.15).timeout
	print("FAILURES=", fails)
	quit(1 if fails > 0 else 0)
