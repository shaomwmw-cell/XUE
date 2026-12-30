extends SceneTree

# 1.32 · P2 回归：本局谜案（种子 → 答案/线索/事件池）、房主下发与重连答案不变、
# 事件池互斥与出口保护、连续三局变化。不构建完整世界，纯逻辑 + 轻量桩。

var fails := 0
var Case
var sh
var dnode
var gstub
var wstub
var eq
var hunter

func ck(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func make_script(src: String) -> GDScript:
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g

func run() -> void:
	Case = load("res://scripts/night_case.gd")
	var NC := load("res://scripts/night_case.gd")
	var SP := load("res://scripts/scare_pool.gd")

	# ---------- A. 确定性与池结构 ----------
	var seen_codes: Dictionary = {}
	var seen_pools: Dictionary = {}
	var seen_texts: Dictionary = {}
	for ch in [0, 1]:
		for seed in [1, 2, 3, 77, 99991]:
			var c: Dictionary = NC.make(seed, ch)
			var c2: Dictionary = NC.make(seed, ch)
			ck(c == c2, "同种子同章完全可复现 seed=%d ch=%d" % [seed, ch])
			ck(c.code.length() == 3 and c.code.is_valid_int(), "答案为 3 位数字 seed=%d ch=%d" % [seed, ch])
			ck(c.clues.size() == 2, "两章各两条交叉线索 seed=%d ch=%d" % [seed, ch])
			ck(int(c.glitch) >= 1 and int(c.glitch) <= 2, "监控破绽人数有界 seed=%d ch=%d" % [seed, ch])
			var counts: Dictionary = {}
			var distinct: Dictionary = {}
			for e in c.pool:
				var k: String = SP.kind_of(str(e))
				counts[k] = int(counts.get(k, 0)) + 1
				distinct[str(e)] = true
			ck(c.pool.size() == 96 and distinct.size() == 96 and counts.size() == 4 and \
				int(counts.get("echo", 0)) == 24 and int(counts.get("shadow", 0)) == 24 and \
				int(counts.get("blackout", 0)) == 24 and int(counts.get("double", 0)) == 24,
				"事件池 96 项 / 四类各 24 变体无重复 seed=%d ch=%d" % [seed, ch])
			seen_codes[c.code] = true
			seen_pools[str(c.pool)] = true
			seen_texts[c.first_text + c.second_text] = true
	ck(seen_codes.size() >= 2, "连续多局答案有变化（%d 种）" % seen_codes.size())
	ck(seen_pools.size() >= 2, "连续多局事件池顺序有变化（%d 种）" % seen_pools.size())
	ck(seen_texts.size() >= 2, "连续多局线索文本有变化（%d 种）" % seen_texts.size())

	# ---------- B. 线索唯一可解（单人顺序 / 多人分头核对） ----------
	for ch in [0, 1]:
		for seed in [1, 2, 3, 77, 99991]:
			var c: Dictionary = NC.make(seed, ch)
			var pair_text: String = "%02d" % int(c.pair)
			var last_text: String = str(c.last)
			ck(c.code.substr(0, 2) == pair_text and c.code.substr(2, 1) == last_text,
				"答案 = 前两位 + 末位 seed=%d ch=%d" % [seed, ch])
			ck(c.first_text.contains(pair_text), "第一条线索给出前两位 seed=%d ch=%d" % [seed, ch])
			var marker: String = "-%s" % last_text if ch == 0 else "03:0%s" % last_text
			ck(c.second_text.contains(marker), "第二条线索给出末位 seed=%d ch=%d" % [seed, ch])
			ck(pair_text + last_text == c.code, "分头核对合并即答案 seed=%d ch=%d" % [seed, ch])
			ck(c.clues[0].text == c.first_text and c.clues[1].text == c.second_text,
				"线索文本与派生字段一致 seed=%d ch=%d" % [seed, ch])
			var ids: Array = NC.clue_ids(ch)
			ck(ids[0] == c.clues[0].id and ids[1] == c.clues[1].id,
				"clue_ids 与线索 id 一致 ch=%d" % ch)
			for id in ids: ck(str(id).begins_with("case_"), "线索 id 独立命名空间 %s" % id)
	ck(NC.clue_ids(0) != NC.clue_ids(1), "两章线索 id 不冲突")

	# ---------- C. 桩：房主下发、快照、apply ----------
	gstub = Node.new()
	gstub.set_script(make_script("""
extends Node
var chapter := 0
var state_seq := 7
var last_state_seq := 0
var remote_players := {}
var remote_targets := {}
var member_ids: Array = []
var journal_entries: Array = []
var clue_label: Label
var net = null
var phone := false
var player = null
var hands_rect = null
var audio = null
var ui_frame: Control
var doc_panel: Control
var journal_panel: Control
var pause_panel: Control
var prompt_bg: Control
var focus_ring: Control
func _show_subtitle(_t: String, _d: float = 3.0) -> void: pass
func _update_journal() -> void: pass
func _save_now() -> void: pass
func my_seat_id() -> int: return 1
"""))
	gstub.clue_label = Label.new()
	gstub.ui_frame = Control.new()
	for f in ["doc_panel", "journal_panel", "pause_panel", "prompt_bg", "focus_ring"]:
		gstub.set(f, Control.new())
	var pstub := Node.new()
	pstub.set_script(make_script("""
extends Node
var camera: Camera3D
var legs: Node3D
var input_enabled := true
func release_mouse() -> void: pass
func mouse_capture() -> void: pass
"""))
	pstub.camera = Camera3D.new()
	pstub.legs = Node3D.new()
	gstub.player = pstub

	wstub = Node3D.new()
	wstub.set_script(make_script("""
extends Node3D
var flags := {}
var doors := {}
var equipment: Node
var applied: Array = []
func apply_case(c: Dictionary) -> void:
	applied.append(c)
"""))
	eq = Node.new()
	eq.set_script(make_script("""
extends Node
var CODES := ["731", "406"]
var chapter := 0
var code := ""
var units := {}
func set_code(c: String) -> void:
	code = c
	CODES[chapter] = c
func refresh(_f: Dictionary, _s: String = "") -> void: pass
"""))
	wstub.equipment = eq
	wstub.doors["gate"] = {"clear": true, "pos": Vector3(10, 1.2, 4), "open": false}

	sh = load("res://scripts/night_shift.gd").new()
	sh.game = gstub
	sh.world = wstub
	sh.cover = Control.new()
	dnode = load("res://scripts/haunt_director.gd").new()
	dnode.world = wstub
	sh.director = dnode
	sh.hunter = null

	var seed0: int = 4242
	var case0: Dictionary = NC.make(seed0, 0)
	sh.set_case(seed0)
	ck(sh.case_seed == seed0, "房主设置本局种子")
	ck(sh.case_code() == case0.code, "shift 答案与谜案一致")
	ck(eq.CODES[0] == case0.code and eq.code == case0.code, "保险柜答案按种子改写")
	ck(wstub.applied.size() == 1 and wstub.applied[0].code == case0.code, "世界收到并注入两条动态线索")
	ck(dnode.pool == case0.pool and dnode.glitch == int(case0.glitch), "事件池与破绽人数随种子下发")

	var snap: Dictionary = sh.snapshot()
	ck(int(snap.get("case", 0)) == seed0, "快照带本局种子（房主权威下发）")
	var applied_snap: Dictionary = snap.duplicate(true)
	applied_snap["seq"] = 7
	applied_snap["message"] = ""
	applied_snap["power"] = false
	applied_snap["open"] = false
	applied_snap["file"] = false
	sh.apply(applied_snap)
	ck(sh.case_seed == seed0 and eq.CODES[0] == case0.code, "重连/迟到加入应用快照后答案不变")

	# 旧序号快照不能改答案
	var stale: Dictionary = applied_snap.duplicate(true)
	stale["seq"] = 3
	stale["case"] = 999
	gstub.last_state_seq = 7
	sh.apply(stale)
	ck(sh.case_seed == seed0 and eq.CODES[0] == case0.code, "旧序号快照被丢弃，答案不被改")

	# 房主换局（新种子）时答案随之变化
	var seed1: int = 98123
	var case1: Dictionary = NC.make(seed1, 0)
	var fresh: Dictionary = applied_snap.duplicate(true)
	fresh["seq"] = 8
	fresh["case"] = seed1
	sh.apply(fresh)
	ck(sh.case_seed == seed1 and eq.CODES[0] == case1.code, "房主换局后答案按新种子切换")
	sh.set_case(seed0)
	gstub.last_state_seq = 8

	# ---------- D. 事件互斥规则 ----------
	dnode.set_pool(case0.pool, int(case0.glitch))
	var now: int = Time.get_ticks_msec()
	ck(dnode._event_ready(sh), "间隔已过且候选允许时可调度事件")
	dnode.last_at = now
	ck(not dnode._event_ready(sh), "最小间隔内不再抽事件")
	dnode.last_at = 0
	dnode.cooldowns.clear()
	dnode.last_event = ""
	dnode.dark_time = 2.0
	ck(not dnode._allowed("blackout", sh), "停电期间不叠加停电事件")
	ck(dnode._allowed("echo", sh), "停电期间仍可出其它事件")
	dnode.dark_time = 0.0
	sh.breaker_deadline = now + 12000
	ck(not dnode._allowed("blackout", sh), "12 秒合闸窗口不被停电打断")
	sh.breaker_deadline = 0
	hunter = RefCounted.new()
	hunter.set_script(make_script("""
extends RefCounted
var state := "sleep"
"""))
	sh.hunter = hunter
	ck(dnode._allowed("blackout", sh) and dnode._allowed("double", sh), "非追逐状态两类事件均可")
	hunter.state = "chase"
	ck(not dnode._allowed("blackout", sh) and not dnode._allowed("double", sh), "追逐中不叠加停电与替身")
	ck(dnode._allowed("shadow", sh), "追逐中仍可出非互斥异象")
	hunter.state = "sleep"
	dnode.cooldowns["shadow"] = now + 10000
	ck(not dnode._allowed("shadow", sh), "同类事件冷却期内不再出现")
	dnode.cooldowns.clear()
	dnode.last_event = "echo"
	ck(not dnode._allowed("echo", sh), "不连续重复同一事件")
	ck(dnode._allowed("shadow", sh), "换类事件不受上一事件限制")
	dnode.last_event = ""

	# ---------- E. 出口保护 ----------
	ck(dnode._near_exit(Vector3(10, 0, 5), sh), "唯一出口附近判为禁放区")
	ck(not dnode._near_exit(Vector3(-20, 0, -10), sh), "远离出口可正常放事件")
	ck(dnode.EXIT_KEEP >= 4.0 and dnode.MIN_GAP >= 15.0, "出口安全距离与最小间隔门槛生效")

	# ---------- F. 三局事件序列可复现且有变化 ----------
	var seqs: Dictionary = {}
	for seed in [11, 22, 33]:
		var c: Dictionary = NC.make(seed, 0)
		dnode.set_pool(c.pool, int(c.glitch))
		var got: Array = []
		for i in c.pool.size(): got.append(dnode._next_event())
		ck(got == c.pool, "种子事件池按序取用 seed=%d" % seed)
		seqs[str(got)] = true
	ck(seqs.size() == 3, "连续三局事件序列各不相同且可复现")

	# ---------- G. 监控破绽可识别 ----------
	for seed in [1, 2, 3, 77, 99991]:
		var c: Dictionary = NC.make(seed, 1)
		ck(int(c.glitch) >= 1 and int(c.glitch) <= 2, "监控人数破绽为可辨认的 1~2 人 seed=%d" % seed)
		ck(c.clues[0].title.ends_with("封条前两位") and c.clues[1].title.ends_with("封条末位"),
			"两处线索分别对应监控两路镜头 seed=%d" % seed)

	print("P2_CASE_FAILURES=", fails)
	print("DONE")
	quit(1 if fails > 0 else 0)
