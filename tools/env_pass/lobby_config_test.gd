extends SceneTree
# 1.30 P1-3：房间配置版本、旧准备作废、开局前逐人核对版本。

class NetStub extends Node:
	var active := true
	var is_host := true
	var my_id := 1
	var selected_chapter := 0
	var mode := "direct"
	var cmds := []
	var events := []
	var starts := 0
	func send_cmd(cmd: String, arg: String) -> void: cmds.append([cmd, arg])
	func send_event(kind: String, text: String) -> void: events.append([kind, text])
	func start_game() -> void: starts += 1
	func close() -> void: active = false

var g
var net
var fails := 0

func ck(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func profile(id: int, ready: bool, ver: int) -> String:
	return JSON.stringify(["值班员%d" % id, "default", ready, 12.0, ver])

func last_cmd(cmd: String) -> String:
	for i in range(net.cmds.size() - 1, -1, -1):
		if net.cmds[i][0] == cmd: return str(net.cmds[i][1])
	return ""

func run() -> void:
	g = load("res://scenes/menu.tscn").instantiate()
	root.add_child(g)
	await process_frame
	net = NetStub.new()
	root.add_child(net)
	g.net = net
	g.member_ids = [1, 2, 3, 4]
	g.room_cfg_ver = 0
	g.lobby_pace = 1
	g.lobby_cfg_hint = ""
	g.ready_for_shift = false
	g.profiles.clear()

	# 四人按当前版本准备
	for id in [2, 3, 4]:
		g._room_event(id, "profile", profile(id, true, 0))
	g._draw_team()
	ck(g._cfg_all_acked(), "四人确认版本 0 → _cfg_all_acked 通过")
	ck(not g.lobby_start.disabled, "四人准备后房主可开局")
	ck(g.lobby_status.text.find("人员就绪") >= 0, "大厅状态显示人员就绪")

	# 房主改章：版本自增、旧准备作废
	var v0: int = int(g.room_cfg_ver)
	g._lobby_toggle_ch()
	ck(g.room_cfg_ver == v0 + 1, "房主改章后配置版本自增")
	ck(g.lobby_ch == 1 and int(net.selected_chapter) == 1, "房主章节与 net.selected_chapter 同步为住院楼")
	ck(not g.ready_for_shift, "房主本地准备被清空")
	ck(g.lobby_start.disabled, "旧准备不能直接开局")
	ck(g.lobby_cfg_hint != "" and g.lobby_status.text.find("配置已更新") >= 0, "大厅突出显示配置变化")
	ck(last_cmd("lobby_cfg").begins_with("1/1/1/"), "广播 lobby_cfg 含版本/章节/频率/原因")
	ck(last_cmd("lobby_ch") == "1", "广播 lobby_ch 兼容旧通道")
	ck(not g._cfg_all_acked(), "仍有队友未确认新版本时禁止开局")
	ck(g.lobby_slots[1].text.find("待重新准备") >= 0, "旧准备的队友显示待重新准备")

	# 旧版本 profile 即使带 ready=true 也不能生效
	g._room_event(2, "profile", profile(2, true, 0))
	ck(not bool(g.profiles[2][2]), "房主拒绝旧版本的准备标记")
	var s0: int = int(net.starts)
	g.lobby_start.pressed.emit()
	ck(net.starts == s0, "开局核对未通过时不调用 start_game")

	# 模拟客端收到 lobby_cfg
	g.net.is_host = false
	g.net.my_id = 2
	g.ready_for_shift = true
	g.room_cfg_ver = 0  # 客端尚未收到新配置
	g.lobby_cfg_hint = ""
	g.profiles[2] = ["值班员2", "default", true, 12.0, 0]
	g._net_cmd("lobby_cfg", "1/1/2/异象频率改为密集")
	ck(g.room_cfg_ver == 1, "客端配置版本同步")
	ck(g.lobby_pace == 2 and g.shift.intensity == 2, "客端异象频率与 shift.intensity 同步为密集")
	ck(g.lobby_ch == 1, "客端章节按钮同步")
	ck(not g.ready_for_shift, "客端旧准备被清空")
	ck(g.lobby_cfg_hint != "", "客端突出显示配置变化")
	var sent := false
	for e in net.events:
		if e[0] == "profile" and JSON.parse_string(e[1]).size() >= 5 and int(JSON.parse_string(e[1])[4]) == 1:
			sent = true
	ck(sent, "客端按新版本重发 profile")

	# 回到房主：全员按新版本重新准备后可开局
	g.net.is_host = true
	g.net.my_id = 1
	for id in [2, 3, 4]:
		g._room_event(id, "profile", profile(id, true, 1))
	g._draw_team()
	ck(g._cfg_all_acked(), "全员确认版本 1 → 核对通过")
	ck(not g.lobby_start.disabled, "重新准备后可开局")
	ck(g.lobby_cfg_hint == "", "全员重新准备后变化提示自动消失")
	g.lobby_start.pressed.emit()
	ck(net.starts == s0 + 1, "核对通过后调用 start_game")

	# 改异象频率同样触发版本变化
	g._lobby_toggle_pace()
	ck(g.room_cfg_ver == 2, "切换异象频率后配置版本再自增")
	ck(g.lobby_pace == 0, "频率按 仅剧情/标准/密集 循环")
	ck(g.shift.intensity == 0, "房主 shift.intensity 随大厅频率变化")
	ck(g.lobby_start.disabled, "频率变化后旧准备再次作废")

	# 兼容旧版 4 项 profile（无版本字段）
	g._room_event(3, "profile", JSON.stringify(["值班员3", "default", true, 12.0]))
	ck(g.profiles[3].size() == 5 and int(g.profiles[3][4]) == 0, "旧 4 项 profile 补默认版本 0")
	ck(not bool(g.profiles[3][2]), "旧格式准备在当前版本下不生效")

	# 成员变化时房主补齐配置版本
	g._refresh_lobby("ABC123", [1, 2, 3, 4], true)
	ck(last_cmd("lobby_cfg").begins_with("2/"), "_refresh_lobby 广播当前配置版本")

	print("LOBBY_FAILURES=", fails)
	quit(1 if fails > 0 else 0)
