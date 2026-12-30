extends SceneTree

# 1.33 回归：96 条参数化恐怖事件池、提案持续时间区间、分阶段渐进、
# 种子可复现与多局变化、房主下发参数各端一致、director 调度/互斥/出口保护。
# 纯逻辑 + 轻量桩，不构建完整世界。

var fails := 0
var SP
var NC
var dnode
var wstub
var gstub
var shstub
var hx
var audio_stub

const CUES := ["sc_breath","sc_crt","sc_drip","sc_fluorescent","sc_hum","sc_impact",
	"sc_murmur","sc_numbers","sc_radio","sc_scrape","sc_slam","sc_static","sc_step_slow",
	"sc_stinger1","sc_stinger2","sc_stinger3","sc_vhs","sc_whisper1","sc_whisper2",
	"sc_whoosh","extra_clatter","extra_glass","extra_thud","extra_whisper"]
const FXS := ["none","flicker","drop","papers","wheelchair","apparition","stinger","steps","hum"]
const DIST := [2.5, 4.5, 6.5]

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

func _stubs() -> void:
	wstub = Node3D.new()
	wstub.set_script(make_script("""
extends Node3D
var horror: RefCounted
var equipment: Node
var doors := {"gate": {"clear": true, "pos": Vector3(10, 1.2, 4), "open": false}}
var room_lamps: Array = []
var flickers: Array = []
func is_blocked(_x: float, _z: float, _y: float = 0.0) -> bool:
	return false
func _clear_path(_a: Vector3, _b: Vector3, _kind: String) -> bool:
	return true
func horror_flicker(p: Vector3, d: float = 1.6, _b: bool = false) -> void:
	flickers.append([p, d])
"""))
	hx = RefCounted.new()
	hx.set_script(make_script("""
extends RefCounted
var calls: Array = []
func slam(p: Vector3) -> void: calls.append(["slam", p])
func watcher(p: Vector3, _yaw: float, ttl: float, _rim: bool, _eid: int) -> Node3D:
	calls.append(["watcher", p, ttl]); return Node3D.new()
func whisper_at(p: Vector3) -> void: calls.append(["whisper", p])
func behind_local(_c) -> void: calls.append(["behind_local"])
func drop(p: Vector3, kind: String, _s: String, _d: float) -> Node3D:
	calls.append(["drop", p, kind]); return Node3D.new()
func roll_wheelchair(p: Vector3, _yaw: float, _d: float, _dl: float, _du: float) -> Node3D:
	calls.append(["wheelchair", p]); return Node3D.new()
func stinger(_k: String, _v: float) -> void: calls.append(["stinger"])
func steps_behind(_c) -> void: calls.append(["steps"])
func hum(p: Vector3) -> void: calls.append(["hum", p])
"""))
	wstub.horror = hx
	var eq := Node.new()
	eq.set_script(make_script("""
extends Node
func inside(_p: Vector3) -> bool: return false
func refresh(_f: Dictionary, _s: String = "") -> void: pass
"""))
	wstub.add_child(eq)
	wstub.equipment = eq
	audio_stub = RefCounted.new()
	audio_stub.set_script(make_script("""
extends RefCounted
var played: Array = []
func at(name: String, p: Vector3, _v: float = 0.9, _m: int = 0) -> void:
	played.append([name, p])
"""))
	gstub = Node.new()
	gstub.set_script(make_script("""
extends Node
var chapter := 0
var remote_targets := {}
var remote_actors := {}
var conn_by_seat := {}
var player: Node
var audio: RefCounted
var subtitles: Array = []
func seat_of(_c: int) -> int: return 0
func _show_subtitle(t: String, _d: float = 3.0) -> void: subtitles.append(t)
"""))
	var pstub := Node.new()
	pstub.set_script(make_script("""
extends Node
var yaw := 0.0
var char_id := "default"
var camera: Camera3D
"""))
	pstub.camera = Camera3D.new()
	gstub.player = pstub
	gstub.audio = audio_stub
	shstub = Node.new()
	shstub.set_script(make_script("""
extends Node
var status := {}
var game: Node
var world: Node3D
var breaker_deadline := 0
var hunter = null
var intensity := 1
func me() -> int: return 1
func position_of(_id: int) -> Vector3: return Vector3(-10.0, 0.0, 0.0)
func authority() -> bool: return true
"""))
	shstub.game = gstub
	shstub.world = wstub
	dnode = load("res://scripts/haunt_director.gd").new()
	dnode.world = wstub

func run() -> void:
	SP = load("res://scripts/scare_pool.gd")
	NC = load("res://scripts/night_case.gd")
	_stubs()

	# ---------- A. 池表结构 ----------
	var ids: Array = SP.ids()
	ck(ids.size() == 96, "事件池共 96 条，落在提案 80~120 区间")
	var distinct: Dictionary = {}
	var kinds: Dictionary = {}
	var stages: Dictionary = {}
	var bad: Array = []
	for id in ids:
		distinct[str(id)] = true
		var s: Dictionary = SP.spec(str(id))
		if s.is_empty(): bad.append(str(id) + ":empty"); continue
		var k: String = str(s.kind)
		kinds[k] = int(kinds.get(k, 0)) + 1
		stages[int(s.stage)] = int(stages.get(int(s.stage), 0)) + 1
		if not SP.KINDS.has(k): bad.append(str(id) + ":kind")
		if float(s.ttl) <= 0.0 or float(s.ttl) > 30.0: bad.append(str(id) + ":ttl")
		if not CUES.has(str(s.cue)): bad.append(str(id) + ":cue=" + str(s.cue))
		if not FXS.has(str(s.fx)): bad.append(str(id) + ":fx=" + str(s.fx))
		if not DIST.has(float(s.dist)): bad.append(str(id) + ":dist=" + str(s.dist))
		if float(s.flicker) < 0.0 or float(s.flicker) > 2.5: bad.append(str(id) + ":flicker")
		if not (s.text is String): bad.append(str(id) + ":text")
		if SP.kind_of(str(id)) != k: bad.append(str(id) + ":kind_of")
		if SP.spec(str(id)) != s: bad.append(str(id) + ":nondeterministic")
	ck(distinct.size() == 96, "96 条 id 互不重复")
	ck(bad.is_empty(), "每条事件的字段均合法且 spec 为纯查表" + (" " + str(bad.slice(0, 4)) if not bad.is_empty() else ""))
	ck(kinds.size() == 4 and int(kinds.get("echo", 0)) == 24 and int(kinds.get("shadow", 0)) == 24 \
		and int(kinds.get("blackout", 0)) == 24 and int(kinds.get("double", 0)) == 24,
		"4 类表现各 24 个变体")
	ck(int(stages.get(0, 0)) == 32 and int(stages.get(1, 0)) == 40 and int(stages.get(2, 0)) == 24,
		"阶段分布 32 / 40 / 24（铺垫 / 加剧 / 实体变化）")

	# ---------- B. 提案建议的持续时间区间 ----------
	var ranges := {"echo": [3.0, 9.0], "shadow": [4.5, 10.0], "blackout": [4.6, 9.0], "double": [10.0, 14.0]}
	var bad_ttl: Array = []
	for id in ids:
		var s: Dictionary = SP.spec(str(id))
		var r: Array = ranges[str(s.kind)]
		if float(s.ttl) < float(r[0]) or float(s.ttl) > float(r[1]):
			bad_ttl.append(str(id) + ":" + str(s.ttl))
	ck(bad_ttl.is_empty(), "各类型 ttl 落在提案建议区间内" + (" " + str(bad_ttl.slice(0, 4)) if not bad_ttl.is_empty() else ""))
	var stage2_fx := 0
	for id in ids:
		var s: Dictionary = SP.spec(str(id))
		if int(s.stage) == 2 and str(s.fx) != "none": stage2_fx += 1
	ck(stage2_fx >= 18, "后期阶段多为实体/环境变化（%d/24）" % stage2_fx)

	# ---------- C. 分层渐进 ----------
	var ordered_ok: bool = true
	for seed in [1, 2, 3, 77, 99991]:
		for ch in [0, 1]:
			var pool: Array = SP.make(seed, ch)
			if pool.size() != 96: ordered_ok = false
			for i in pool.size():
				if int(SP.spec(str(pool[i])).stage) != SP.stage_of(i): ordered_ok = false
	ck(ordered_ok, "任意种子/章节的池顺序满足「铺垫 → 加剧 → 实体变化」")
	ck(SP.stage_of(0) == 0 and SP.stage_of(31) == 0 and SP.stage_of(32) == 1 \
		and SP.stage_of(71) == 1 and SP.stage_of(72) == 2 and SP.stage_of(95) == 2,
		"池位置阶段边界 32 / 72 正确")
	ck(SP.stage_by_count(0) == 0 and SP.stage_by_count(11) == 0 and SP.stage_by_count(12) == 1 \
		and SP.stage_by_count(35) == 1 and SP.stage_by_count(36) == 2,
		"已播事件数推进渐进阶段")

	# ---------- D. 种子确定性与多局变化 ----------
	var seen: Dictionary = {}
	var same_all: bool = true
	for seed in [11, 22, 33, 44, 55]:
		for ch in [0, 1]:
			var p: Array = SP.make(seed, ch)
			if p != SP.make(seed, ch): same_all = false
			seen[str(p)] = true
	ck(same_all, "同种子同章池顺序完全可复现")
	ck(seen.size() >= 8, "连续多局/两章池顺序有变化（%d 种）" % seen.size())
	ck(SP.make(123, 0) != SP.make(123, 1), "同一种子两章池顺序不同")

	# ---------- E. 房主下发与谜案可解性不回退 ----------
	for seed in [1, 77, 99991]:
		for ch in [0, 1]:
			var c: Dictionary = NC.make(seed, ch)
			ck(c.pool == SP.make(seed, ch), "night_case 下发的池 = ScarePool.make seed=%d ch=%d" % [seed, ch])
			ck(c.code.length() == 3 and c.clues.size() == 2 and int(c.glitch) >= 1 and int(c.glitch) <= 2,
				"扩池不影响答案/线索/监控破绽 seed=%d ch=%d" % [seed, ch])
			var pair_text: String = "%02d" % int(c.pair)
			ck(c.code == pair_text + str(c.last), "答案仍唯一可解 seed=%d ch=%d" % [seed, ch])
	ck(SP.spec("echo").kind == "echo" and SP.spec("shadow").ttl == 9.0,
		"旧裸类型名兜底 spec 可用（老存档/测试桩兼容）")
	ck(SP.spec("unknown_x").is_empty(), "未知 id 返回空 spec")

	# ---------- F. director 调度与参数下发 ----------
	var case0: Dictionary = NC.make(4242, 0)
	dnode.set_pool(case0.pool, int(case0.glitch))
	var got: Array = []
	for i in case0.pool.size(): got.append(dnode._next_event())
	ck(got == case0.pool, "director 按房主种子池顺序取用全部 96 项")
	dnode.set_pool(case0.pool, int(case0.glitch))
	ck(dnode._allowed(SP.kind_of(str(case0.pool[0])), shstub) and dnode._event_ready(shstub),
		"首个变体通过间隔与互斥检查")
	var now: int = Time.get_ticks_msec()
	dnode.last_at = now
	ck(not dnode._event_ready(shstub), "MIN_GAP 内不调度下一变体")
	dnode.last_at = 0
	dnode.cooldowns["echo"] = now + 10000
	ck(not dnode._allowed("echo_03", shstub), "冷却按 kind 分组，变体 id 同样生效")
	dnode.cooldowns.clear()
	dnode.last_event = "echo"
	ck(not dnode._allowed("echo_11", shstub), "同类变体不连续出现")
	dnode.last_event = ""
	dnode.dark_time = 2.0
	ck(not dnode._allowed("blackout_05", shstub), "停电期间变体仍受互斥约束")
	dnode.dark_time = 0.0
	shstub.breaker_deadline = now + 12000
	ck(not dnode._allowed("blackout_21", shstub), "12 秒合闸窗口不被停电变体打断")
	shstub.breaker_deadline = 0
	ck(dnode.EXIT_KEEP >= 4.0 and dnode.MIN_GAP >= 15.0, "出口安全距离与最小间隔门槛保留")

	var data: Array = dnode.choose(shstub)
	ck(data.size() == 11, "联机事件数组仍为 11 字段，协议不扩容")
	var variant: String = str(data[1])
	var sp0: Dictionary = SP.spec(variant)
	ck(not sp0.is_empty() and variant == str(case0.pool[0]), "data[1] 为本局变体 id 且来自种子池")
	ck(int(data[10]) == int(float(sp0.ttl) * 1000.0), "ttl_ms 由 spec 参数派生")
	ck(int(data[8]) == 1 and int(data[9]) > 0, "eid / t0 仍由房主分配")
	ck(dnode.event_log.size() == 1 and str(dnode.event_log[0]) == variant, "事件日志按变体 id 记录")
	ck(dnode.last_event == str(sp0.kind), "冷却/不连续判定按 kind 记录")
	ck(dnode.stage == SP.stage_by_count(1), "渐进阶段随已播事件数推进")

	# ---------- G. play 按 spec 播放与渐进环境变化 ----------
	audio_stub.played.clear()
	hx.calls.clear()
	gstub.subtitles.clear()
	wstub.flickers.clear()
	dnode.play(data, shstub)
	var cue_played: bool = false
	for p in audio_stub.played:
		if str(p[0]) == str(sp0.cue): cue_played = true
	ck(cue_played, "play 播放变体指定的空间音效 " + str(sp0.cue))
	if str(sp0.text) != "":
		ck(gstub.subtitles.has(str(sp0.text)), "play 显示变体的个人字幕")
	else:
		ck(gstub.subtitles.is_empty(), "无字幕变体不弹字幕")
	# 用一条已知 fx 的变体验证环境变化接口与字幕/音效联动
	var fx_var: String = ""
	for id in ids:
		if SP.spec(str(id)).fx == "wheelchair": fx_var = str(id); break
	ck(fx_var != "", "池中存在轮椅位移变体")
	var fx_sp: Dictionary = SP.spec(fx_var)
	var fx_data: Array = data.duplicate()
	fx_data[1] = fx_var
	fx_data[8] = 999
	fx_data[9] = Time.get_ticks_msec()
	fx_data[10] = int(float(fx_sp.ttl) * 1000.0)
	hx.calls.clear()
	gstub.subtitles.clear()
	dnode.play(fx_data, shstub)
	var has_fx: bool = false
	for c in hx.calls:
		if str(c[0]) == str(fx_sp.fx): has_fx = true
	ck(has_fx, "play 按 fx 触发对应环境变化 " + str(fx_sp.fx))
	ck(gstub.subtitles.has(str(fx_sp.text)), "环境变化变体的字幕同步")
	# 后期阶段补低频氛围
	dnode.stage = 2
	hx.calls.clear()
	var hum_data: Array = data.duplicate()
	hum_data[1] = "echo_01"
	hum_data[8] = 1000
	hum_data[9] = Time.get_ticks_msec()
	hum_data[10] = 5000
	dnode.play(hum_data, shstub)
	var has_hum: bool = false
	for c in hx.calls:
		if str(c[0]) == "hum": has_hum = true
	ck(has_hum, "后期阶段额外补一层无实体低频氛围")
	dnode.stage = 0

	# ---------- H. 出口保护仍生效 ----------
	ck(dnode._near_exit(Vector3(10, 0, 5), shstub), "唯一出口附近仍判为禁放区")
	ck(not dnode._near_exit(Vector3(-20, 0, -10), shstub), "远离出口可正常放事件")
	var near_data: Array = dnode.choose(shstub)
	var spot := Vector3(float(near_data[3]), 0.0, float(near_data[4]))
	ck(not dnode._near_exit(spot, shstub), "choose 的落点不落在出口禁放区")

	print("SCARE_POOL_FAILURES=", fails)
	print("DONE")
	quit(1 if fails > 0 else 0)
