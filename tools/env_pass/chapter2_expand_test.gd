extends SceneTree

# 1.31：住院楼（第二章）旧楼连廊扩建回归。
# 覆盖：网格尺寸/坐标锚点不漂移、区域名、通行与连通性、新门与钥匙解锁链、
#       新物品交互与档案、异常数量、主线目标链不变、存档往返。

const STEP := 0.4
const X0 := -34.0
const Z0 := -24.0
const NX := 170
const NZ := 160

var fails := 0
var game
var w
var here := Vector3.ZERO

func _initialize() -> void:
	call_deferred("run")

func ck(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func near(a: float, b: float, eps := 0.001) -> bool:
	return absf(a - b) < eps

func idx(v: float, origin: float) -> int:
	return int(round((v - origin) / STEP))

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
	# 与 clear_test.gd 一致：关着但可开启/已解锁的门洞允许寻路穿过。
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

func reachable(g: Array, from: Vector3, to: Vector3) -> bool:
	var si := idx(from.x, X0); var sj := idx(from.z, Z0)
	var ti := idx(to.x, X0); var tj := idx(to.z, Z0)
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
	return false

func stations(target: Vector3, expected: String) -> Array:
	var out: Array = []
	for r in [0.85, 1.15, 1.5, 1.85, 2.15]:
		for i in 36:
			var a := TAU * float(i) / 36.0
			var o := Vector3(target.x + cos(a) * r, 0.0, target.z + sin(a) * r)
			var blocked := false
			for d in [Vector2.ZERO, Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
				if w.is_blocked(o.x + d.x, o.z + d.y): blocked = true; break
			if blocked: continue
			var dir: Vector3 = (target - (o + Vector3.UP * 1.66)).normalized()
			var prompt: String = w.get_prompt(o, dir, 1.66)
			var hit := (prompt == expected) if expected != "UNLOCK" else prompt.begins_with("解锁")
			if hit: out.append({"o": o, "dir": dir})
	return out

func take(id: String) -> bool:
	var it: Dictionary = {}
	for e in w.interactables:
		if str(e.id) == id: it = e
	if it.is_empty():
		ck(false, id + " 交互物不存在")
		return false
	var all := stations(it.pos, str(it.hint))
	if all.is_empty():
		ck(false, id + " 找不到合法站位/准星提示")
		return false
	var s: Dictionary = all[0]
	w.interact(s.o, s.dir, 1.66)
	var done: bool = bool(it.get("taken", false)) or w.flags.has(id) or w.collected.has(id)
	ck(done, id + " 可交互且生效")
	return done

func open_door(id: String) -> bool:
	if not w.doors.has(id):
		ck(false, id + " 门不存在")
		return false
	var d: Dictionary = w.doors[id]
	var all := stations(d.pos, "UNLOCK")
	if all.is_empty():
		ck(false, id + " 找不到合法站位/解锁提示")
		return false
	var s: Dictionary = all[0]
	w.interact(s.o, s.dir, 1.66)
	ck(bool(d.open), id + " 门开启成功")
	return bool(d.open)

func run() -> void:
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_game(1)
	game.player.input_enabled = false
	w = game.world
	await process_frame
	await process_frame
	ck(w != null and w.has_method("chapter_goal"), "住院楼世界已构建")

	# ---- 网格与坐标锚点 ----
	ck(int(w.COLS) == 18 and int(w.ROWS) == 17, "网格 18x17（原 18x11）")
	ck(w.GRID.size() == 17, "GRID 行数 = 17")
	var lens_ok := true
	for row in w.GRID:
		if str(row).length() != 18: lens_ok = false
	ck(lens_ok, "GRID 每行长度 = 18")
	ck(near(w._wx(3.0), -17.6) and near(w._wz(5.0), 0.0), "锚点：_wx(3)=-17.6 / _wz(5)=0（旧坐标不漂移）")
	ck(near(w._wx(14.0), 17.6) and near(w._wz(11.0), 19.2), "锚点：_wx(14)=17.6 / _wz(11)=19.2")
	var c0: Vector2i = w.cell_of(-17.6, 0.0)
	ck(c0.x == 3 and c0.y == 5, "cell_of 旧走廊坐标仍映射到 (3,5)")
	var c1: Vector2i = w.cell_of(-17.6, 19.2)
	ck(c1.x == 3 and c1.y == 11, "cell_of 新连廊坐标映射到 (3,11)")
	ck(w.spawn_pos.distance_to(Vector3(-20.8, 0, 0.0)) < 0.3, "出生点仍在住院楼走廊")

	# ---- 区域名 ----
	ck(w.region_of(Vector2i(3, 11)) == "旧楼连廊", "region_of 连廊 = 旧楼连廊")
	ck(w.region_of(Vector2i(3, 14)) == "配液间", "region_of 西南新房 = 配液间")
	ck(w.region_of(Vector2i(9, 14)) == "值班室", "region_of 中南新房 = 值班室")
	ck(w.region_of(Vector2i(14, 14)) == "太平间", "region_of 东南新房 = 太平间")
	ck(w.region_of(Vector2i(8, 8)) == "护士站", "region_of 既有区域不变（护士站）")

	# ---- 通行与连通 ----
	ck(not w.is_blocked(-17.6, 19.2), "连廊中线可通行")
	ck(w.is_blocked(-8.0, 28.8), "新房之间的隔墙不可穿")
	ck(w.is_blocked(1.6, 35.2), "新外墙不可穿")
	var door_ids := ["w_supply", "w_duty", "w_morgue"]
	for id in door_ids:
		ck(w.doors.has(id), "新增门 " + id + " 存在")
	ck(not w.doors["w_morgue"].open and str(w.doors["w_morgue"].need) == "morgue_key", "太平间初始上锁")
	# 打开两扇无锁门后，BFS 从出生点可走到三间新房与连廊两端
	w.doors["w_supply"].open = true
	w.doors["w_duty"].open = true
	var g := free_grid()
	ck(reachable(g, w.spawn_pos, Vector3(-17.6, 0, 19.2)), "出生点 → 旧楼连廊可达")
	ck(reachable(g, w.spawn_pos, Vector3(-17.6, 0, 28.8)), "出生点 → 配液间可达")
	ck(reachable(g, w.spawn_pos, Vector3(1.6, 0, 28.8)), "出生点 → 值班室可达")
	w.doors["w_supply"].open = false
	w.doors["w_duty"].open = false

	# ---- 新物品与解锁链 ----
	var ids := ["wing_notice", "supply_log", "roster_note", "morgue_key", "duty_card", "morgue_tag"]
	for id in ids:
		var found := false
		for e in w.interactables:
			if str(e.id) == id: found = true
		ck(found, "新增线索 " + id + " 存在")
	var mk: Dictionary = {}
	for e in w.interactables:
		if str(e.id) == "morgue_key": mk = e
	ck(not mk.is_empty() and not bool(mk.get("node", Node3D.new()).visible), "值班表未读时太平间钥匙不可见")
	take("roster_note")
	w._refresh_gates()
	ck(bool(mk.get("node").visible), "读过值班表后太平间钥匙出现")
	take("morgue_key")
	ck(w.collected.has("morgue_key"), "已持有太平间钥匙")
	open_door("w_morgue")
	var archives_before: int = int(w.archives)
	take("supply_log")
	take("duty_card")
	take("wing_notice")
	take("morgue_tag")
	ck(int(w.archives) == archives_before + 3, "3 份新档案计入 archives（值班表此前已计入）")
	ck(w.journal.size() >= 6, "调查日志累计 " + str(w.journal.size()) + " 条")

	# ---- 异常与主线不变 ----
	ck(w.anomalies.specs.size() == 6, "查房异常 6 处（原 4 + 新 2）")
	ck(w.chapter_goal(w.collected) == "去护士站翻看交班本" or w.chapter_goal(w.collected) == "",
		"可选调查线不改变 chapter_goal 主线链")
	ck(w.doors.has("gate") and not w.doors["gate"].open, "后廊铁门仍为最终通关门")

	# ---- 存档往返 ----
	var st: Dictionary = w.export_state()
	ck(st.doors_open.has("w_morgue") and bool(st.doors_open["w_morgue"]), "export_state 含新门状态")
	ck(st.taken.has("morgue_key"), "export_state 含新钥匙")
	w.import_state(st)
	ck(bool(w.doors["w_morgue"].open), "import_state 恢复新门")
	ck(w.collected.has("morgue_key"), "import_state 恢复新钥匙")
	ck(not w.doors["w_morgue"].has("opening"), "import_state 不给普通门误加 opening 键")

	print("C2_EXPAND_FAILURES=%d" % fails)
	print("DONE")
	quit(0 if fails == 0 else 1)
