extends SceneTree

# 1.35 回归：门诊 8 房 / 住院 9 房逐房间交互谜题。
# 覆盖：谜题定义与单人替代解法、纯逻辑步骤/复位/幂等、两章世界内道具可达与准星不抢主线、
#       实际 interact 解谜、flags/journal/archives 存档往返、reset 复原、主菜单三坐标保护。

const RP = preload("res://scripts/room_puzzles.gd")
const MAIN_SRC := "res://scripts/main.gd"

var fails := 0
var game
var w

func _initialize() -> void:
	call_deferred("run")

func ck(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func stations(target: Vector3, expected: String) -> Array:
	var out: Array = []
	for r in [0.85, 1.15, 1.5, 1.85, 2.15]:
		for i in 24:
			var a := TAU * float(i) / 24.0
			var o := Vector3(target.x + cos(a) * r, 0.0, target.z + sin(a) * r)
			var blocked := false
			for d in [Vector2.ZERO, Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
				if w.is_blocked(o.x + d.x, o.z + d.y): blocked = true; break
			if blocked: continue
			var dir: Vector3 = (target - (o + Vector3.UP * 1.66)).normalized()
			if w.get_prompt(o, dir, 1.66) == expected:
				out.append({"o": o, "dir": dir})
			if out.size() >= 2: return out
	return out

func find_it(pid: String, choice: String) -> Dictionary:
	for it in w.interactables:
		if str(it.get("puzzle_id", "")) == pid and str(it.get("choice", "")) == choice:
			return it
	return {}

func hit(it: Dictionary) -> bool:
	var all := stations(it.pos, str(it.hint))
	if all.is_empty():
		ck(false, str(it["id"]) + " 无合法站位/准星提示（" + str(it.hint) + "）")
		return false
	var s: Dictionary = all[0]
	w.interact(s.o, s.dir, 1.66)
	return true

func logical_checks() -> void:
	var p := RP.new()
	ck(p.all().size() == 17, "门诊 8 + 住院 9 = 17 个房间谜题")
	ck(p.for_chapter(1).size() == 8 and p.for_chapter(2).size() == 9, "按章分组 8 / 9")
	var seen := {}
	for d in p.all():
		var id: String = str(d["id"])
		ck(not seen.has(id) and str(d["chapter"]) in ["1", "2"], "谜题 id 唯一且章节合法 " + id)
		seen[id] = true
		ck(str(d["clue_title"]).length() > 4 and str(d["clue_text"]).length() > 20, "线索文本完整 " + id)
		ck(str(d["reward_title"]).length() > 4 and str(d["reward_text"]).length() > 20, "奖励文本完整 " + id)
		ck(str(d.get("scare", "")).length() > 4, "房间恐怖反馈存在 " + id)
		ck(bool(d.get("archive", false)), "单人可解且计入旧物档案 " + id)
		var opts := {}
		for o in d["options"]:
			opts[str(o["id"])] = true
			ck(str(o["label"]).length() > 0, "选项标签可读 " + id + "/" + str(o["id"]))
		var sol: Array = d["solution"]
		ck(sol.size() >= 1 and sol.size() <= opts.size(), "步骤数合法 " + id)
		var used := {}
		for s in sol:
			ck(opts.has(str(s)) and not used.has(str(s)), "解法选项均存在且不重复 " + id + "/" + str(s))
			used[str(s)] = true
		# 纯逻辑：线索只记一次、错选复位、正确顺序逐步推进、完成后幂等
		var flags := {}
		var journal: Array = []
		ck(not p.is_solved(flags, id) and p.step_of(flags, id) == 0, "初始未解 " + id)
		var r1: Dictionary = p.act(id, "clue", flags, journal)
		var r2: Dictionary = p.act(id, "clue", flags, journal)
		ck(r1["status"] == "clue" and r2["status"] == "done" and journal.size() == 1, "线索只入档一次 " + id)
		var wrong: String = ""
		for o in d["options"]:
			if str(o["id"]) != str(sol[0]): wrong = str(o["id"]); break
		var rw: Dictionary = p.act(id, wrong, flags, journal)
		ck(rw["status"] == "reset" and p.step_of(flags, id) == 0, "错选复位 " + id)
		for i in range(sol.size()):
			var r: Dictionary = p.act(id, str(sol[i]), flags, journal)
			if i + 1 < sol.size():
				ck(r["status"] == "advance" and int(r["step"]) == i + 1, "第 %d 步推进 %s" % [i + 1, id])
			else:
				ck(r["status"] == "solved" and int(r["archives_delta"]) == 1, "解谜完成并发放档案 " + id)
				ck(str(r["scare"]) == str(d["scare"]), "完成触发专属恐怖反馈 " + id)
		ck(p.is_solved(flags, id) and p.step_of(flags, id) == sol.size(), "完成标志与步数一致 " + id)
		ck(journal.size() == 2, "线索 + 奖励共 2 条日志 " + id)
		var again: Dictionary = p.act(id, str(sol[0]), flags, journal)
		ck(again["status"] == "done" and journal.size() == 2, "完成后幂等不重复发放 " + id)
		ck(flags.has(p.solved_key(id)) and flags.has(p.clue_key(id)), "进度全在 flags 内可随快照同步 " + id)

func world_checks(mode: int) -> void:
	var chapter: int = mode + 1
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_game(mode)
	game.player.input_enabled = false
	w = game.world
	await process_frame
	await process_frame
	var p := RP.new()
	ck(w != null and w.puzzles != null, "第 %d 章世界已挂载谜题模块" % chapter)
	var defs: Array[Dictionary] = p.for_chapter(chapter)
	ck(w.interactables.size() > 40, "第 %d 章交互物含新增谜题道具（%d）" % [chapter, w.interactables.size()])
	var archives0: int = int(w.archives)
	var journal0: int = w.journal.size()
	for d in defs:
		var pid: String = str(d["id"])
		# 线索与每个选项的格点必须在可通行房间内，且同一房间（单人替代解法）
		var cells: Array[Vector2i] = []
		var cl: Dictionary = d["clue"]
		var cp := Vector3(w._wx(float(d["c"]) + float(cl["dc"])), float(cl["y"]), w._wz(float(d["r"]) + float(cl["dr"])))
		var cc: Vector2i = w.cell_of(cp.x, cp.z)
		ck(w.GRID[cc.y][cc.x] == ".", "线索牌不在墙内 " + pid)
		cells.append(cc)
		var regions := {}
		regions[w.region_of(cc)] = true
		for o in d["options"]:
			var op := Vector3(w._wx(float(d["c"]) + float(o["dc"])), float(o["y"]), w._wz(float(d["r"]) + float(o["dr"])))
			var oc: Vector2i = w.cell_of(op.x, op.z)
			ck(w.GRID[oc.y][oc.x] == ".", "选项牌不在墙内 " + pid + "/" + str(o["id"]))
			cells.append(oc)
			regions[w.region_of(oc)] = true
		ck(regions.size() == 1, "线索与全部选项同处一房间（单人可独立解） " + pid)
		# 世界内交互：读线索 → 错选复位 → 正确顺序解开
		var clue_it: Dictionary = find_it(pid, "clue")
		ck(not clue_it.is_empty(), "线索牌已生成 " + pid)
		if not clue_it.is_empty():
			ck(hit(clue_it), "线索牌可读 " + pid)
			ck(p.has_clue(w.flags, pid), "线索标记写入 flags " + pid)
		var sol: Array = d["solution"]
		var wrong_it: Dictionary = {}
		for o in d["options"]:
			if str(o["id"]) != str(sol[0]): wrong_it = find_it(pid, str(o["id"])); break
		if not wrong_it.is_empty():
			ck(hit(wrong_it), "错选项可交互且复位 " + pid)
			ck(p.step_of(w.flags, pid) == 0, "错选后步数归零 " + pid)
		for i in range(sol.size()):
			var it: Dictionary = find_it(pid, str(sol[i]))
			ck(not it.is_empty(), "选项牌已生成 " + pid + "/" + str(sol[i]))
			if it.is_empty(): continue
			ck(hit(it), "正确选项可交互 " + pid + "/" + str(sol[i]))
			ck(p.step_of(w.flags, pid) == i + 1, "世界内步数推进 " + pid)
		ck(p.is_solved(w.flags, pid), "世界内谜题完成 " + pid)
		ck(find_it(pid, "clue").node.visible == false, "完成后线索牌隐藏 " + pid)
		ck(find_it(pid, str(sol[0])).node.visible == false, "完成后选项牌隐藏 " + pid)
	ck(w.archives == archives0 + defs.size(), "第 %d 章 %d 份新档案计入 archives" % [chapter, defs.size()])
	ck(w.journal.size() == journal0 + defs.size() * 2, "第 %d 章每谜题线索+奖励各 1 条日志" % chapter)
	# 存档往返与重置
	var saved: Dictionary = w.export_state()
	w.import_state(saved)
	var ok := true
	for d in defs:
		if not p.is_solved(w.flags, str(d["id"])): ok = false
		if find_it(str(d["id"]), "clue").node.visible: ok = false
	ck(ok, "第 %d 章 export/import 后谜题状态与可见性完整保留" % chapter)
	ck(w.archives == archives0 + defs.size() and w.journal.size() == journal0 + defs.size() * 2, "第 %d 章往返后档案与日志不丢失" % chapter)
	w.reset_game()
	ok = true
	for d in defs:
		if p.is_solved(w.flags, str(d["id"])): ok = false
		if not find_it(str(d["id"]), "clue").node.visible: ok = false
	ck(ok and w.archives == archives0, "第 %d 章 reset_game 后谜题完全复原" % chapter)
	game.queue_free()
	await process_frame

func run() -> void:
	logical_checks()
	await world_checks(0)
	await world_checks(1)
	var m := FileAccess.get_file_as_string(MAIN_SRC)
	ck(m.contains('"开始夜班", 84, 378, 386, 76'), "主菜单 TAP_SOLO 坐标未动")
	ck(m.contains('["序章    /    门诊楼", "第一章    /    住院楼"][idx], 40, 116 + idx * 84'), "主菜单 TAP_FIRST_CHAPTER 坐标未动")
	var vp_root: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var v := FileAccess.get_file_as_string(vp_root + "/../tools/droid/crashfix/verify_release.py")
	ck(v.contains("TAP_SOLO = (335, 452)") and v.contains("TAP_FIRST_CHAPTER = (318, 580)") and v.contains("TAP_CHAPTER1_ENTRY = (780, 372)"), "verify_release.py 三坐标保持")
	print("ROOM_PUZZLES_FAILURES=", fails)
	print("DONE")
	quit()
