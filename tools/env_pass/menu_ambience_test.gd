extends SceneTree

# 1.34 回归：动态主菜单组合层的 typed signal 契约、浮尘/人影时长区间、
# 停留隐藏事件、静态背景选项与按压反馈，以及验收三坐标不被改动。
# 纯逻辑 + 轻量 Control 桩，不构建完整世界。

var fails := 0
var A
var VS

func ck(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	A = load("res://scripts/menu_ambience.gd")
	VS = load("res://scripts/visual_settings.gd")

	# ---------- A. 常量与提案参数 ----------
	ck(A.DUST_COUNT == 36, "浮尘 36 点")
	ck(A.STAND_MIN >= 5.0 and A.STAND_MAX <= 10.0, "远处站立人影 5~10 秒")
	ck(A.CROSS_MIN >= 3.0 and A.CROSS_MAX <= 5.0, "走廊横穿人影 3~5 秒")
	ck(A.HIDDEN_DWELL == 45.0, "首页停留 45 秒触发隐藏事件")
	ck(A.GAP_MIN >= 12.0 and A.CAMERA_DRIFT <= 3.0, "事件间隔与镜头微移保持克制")

	var a = A.new()
	ck(a.has_signal("silhouette_shown") and a.has_signal("hidden_event_triggered") and a.has_signal("press_feedback"), "三个 typed signal 均已声明")
	var sig: Dictionary = {}
	for s in a.get_signal_list():
		sig[str(s.name)] = s
	ck((sig["silhouette_shown"].args as Array).size() == 2, "silhouette_shown 携带 kind 与 duration")
	ck((sig["hidden_event_triggered"].args as Array).size() == 1, "hidden_event_triggered 携带字幕文本")
	ck((sig["press_feedback"].args as Array).is_empty(), "press_feedback 为无参信号")

	# ---------- B. 组合层初始化 ----------
	a.setup(1560.0, 720.0)
	ck(a.size == Vector2(1560.0, 720.0), "层尺寸跟随视口")
	ck(a.mouse_filter == Control.MOUSE_FILTER_IGNORE, "氛围层不拦截按钮点击")
	ck(a.dust != null and a.figure != null, "浮尘与人影为独立绘制子节点")
	ck(a.dust.mouse_filter == Control.MOUSE_FILTER_IGNORE and a.figure.mouse_filter == Control.MOUSE_FILTER_IGNORE, "子层同样不拦截输入")
	ck(a._dust_pos.size() == A.DUST_COUNT and a._dust_phase.size() == A.DUST_COUNT, "浮尘点阵已初始化")
	a.resize(1280.0, 720.0)
	ck(a.dust.size == Vector2(1280.0, 720.0) and a.figure.size == Vector2(1280.0, 720.0), "resize 同步子层")
	a.resize(1560.0, 720.0)

	var shown: Array = []
	var hidden: Array = []
	var pressed: Array = []
	a.silhouette_shown.connect(func(k: String, d: float): shown.append([k, d]))
	a.hidden_event_triggered.connect(func(t: String): hidden.append(t))
	a.press_feedback.connect(func(): pressed.append(1))

	# ---------- C. 人影调度与提案时长 ----------
	a.advance(9.0)
	ck(shown.size() >= 1, "首个时间窗内出现人影")
	ck(a.event_log.size() == shown.size(), "事件日志与信号次数一致")
	for e in shown:
		var kind: String = str(e[0])
		var dur: float = float(e[1])
		ck(kind == "stand" or kind == "cross", "人影类型合法 " + kind)
		if kind == "stand":
			ck(dur >= A.STAND_MIN and dur <= A.STAND_MAX, "站立时长落在 5~10 秒")
		else:
			ck(dur >= A.CROSS_MIN and dur <= A.CROSS_MAX, "横穿时长落在 3~5 秒")
	a._rng.seed = 20261230
	for i in 240: a.advance(0.5)
	ck(a.event_log.size() >= 3, "长停留下人影多次出现")
	var kinds: Dictionary = {}
	for k in a.event_log: kinds[k] = true
	ck(kinds.size() == 2, "站立与横穿两种表现都会出现")
	ck(a._gap <= A.GAP_MAX and a._gap > 0.0, "间隔受 GAP_MAX 约束")
	ck(a.position.length() <= A.CAMERA_DRIFT * 1.2, "镜头微移不超过阈值")

	# ---------- D. 停留隐藏事件 ----------
	ck(hidden.size() == 1, "45 秒停留触发一次隐藏事件")
	ck(str(hidden[0]).length() > 0, "隐藏事件带字幕文本")
	ck(a._hidden_fired, "隐藏事件已置触发标记")
	a.advance(60.0)
	ck(hidden.size() == 1, "同一轮停留不重复触发")
	a.note_activity()
	ck(a._dwell == 0.0 and not a._hidden_fired, "交互重置停留计时")
	a.advance(46.0)
	ck(hidden.size() == 2, "重新停留后可再次触发")
	ck(a._hidden_fired and a._hidden_flash > 0.0, "隐藏事件触发贴脸视觉")

	# ---------- E. 按压反馈 ----------
	var root := Control.new()
	var b1 := Button.new()
	var b2 := Button.new()
	root.add_child(b1)
	root.add_child(b2)
	a.wire_press(root)
	ck(a._buttons.size() == 2, "wire_press 找到两个按钮")
	a.wire_press(root)
	ck(a._buttons.size() == 2 and (b1.button_down.get_connections() as Array).size() == 1, "重复接线不会重复连接")
	b1.button_down.emit()
	ck(pressed.size() == 1, "按下触发 press_feedback")
	ck(a._dwell == 0.0, "按下同时重置停留计时")
	b2.button_down.emit()
	ck(pressed.size() == 2, "第二个按钮同样接通")

	# ---------- F. 静态背景选项 ----------
	var before: int = a.event_log.size()
	var hidden_before: int = hidden.size()
	a.set_static_background(true)
	ck(a.static_background and not a.dust.visible and not a.figure.visible, "静态模式隐藏浮尘与人影")
	ck(a.position == Vector2.ZERO and not a._figure_active, "静态模式归零镜头并停掉人影")
	a.advance(180.0)
	ck(a.event_log.size() == before and hidden.size() == hidden_before, "静态模式不再推进任何事件")
	a.set_static_background(false)
	ck(a.dust.visible and a.figure.visible, "关闭静态模式恢复绘制")

	# ---------- G. 设置持久化（备份并还原 user://visual.cfg） ----------
	var cfg_path: String = VS.CFG_PATH
	var backup := ""
	if FileAccess.file_exists(cfg_path): backup = FileAccess.get_file_as_string(cfg_path)
	VS.save_menu(true)
	var cf := ConfigFile.new()
	ck(cf.load(cfg_path) == OK and bool(cf.get_value("menu", "static_background", false)), "静态背景选项写入 visual.cfg")
	VS.save_menu(false)
	cf.load(cfg_path)
	ck(not bool(cf.get_value("menu", "static_background", true)), "静态背景选项可关闭并持久化")
	if backup == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	else:
		var f := FileAccess.open(cfg_path, FileAccess.WRITE)
		if f != null:
			f.store_string(backup)
			f.close()
	ck(true, "测试配置已还原，不污染其它回归项")

	# ---------- H. 验收坐标保护 ----------
	var src := FileAccess.get_file_as_string("res://scripts/main.gd")
	for anchor in ["U.button(mf, \"开始夜班\", 84, 378, 386, 76",
			"U.button(mf, \"多人联机\", 84, 466, 386, 70",
			"U.button(mf, \"章节选择\", 84, 548, 187, 64",
			"U.button(mf, \"游戏设置\", 283, 548, 187, 64"]:
		ck(src.contains(anchor), "主菜单按钮坐标未改 " + anchor)
	ck(src.contains("menu.move_child(menu_ambience, menu_bg.get_index() + 1)"), "氛围层插在背景图之后")
	ck(src.contains("DisplayServer.clipboard_set(code)"), "大厅房间号复制已接入")
	ck(src.contains("_tick_lobby_net_state()"), "大厅重连状态已接入")
	var vp_root: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var vfy := FileAccess.get_file_as_string(vp_root + "/../tools/droid/crashfix/verify_release.py")
	for anchor in ["TAP_SOLO = (335, 452)", "TAP_FIRST_CHAPTER = (318, 580)", "TAP_CHAPTER1_ENTRY = (780, 372)"]:
		ck(vfy.contains(anchor), "验收点击坐标未改 " + anchor)

	print("MENU_AMB_FAILURES=", fails)
	print("DONE")
	quit(1 if fails > 0 else 0)
