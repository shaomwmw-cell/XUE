extends SceneTree

# 1.34.1 回归：双源版本检测、语义化版本比较、GitHub/蒲公英响应解析、
# 公告兜底、失败静默、signal 契约、main.gd 弹窗与菜单坐标保护。

var fails := 0
var UC
const MAIN_SRC := "res://scripts/main.gd"

func ck(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	UC = load("res://scripts/update_checker.gd")
	ck(UC != null, "update_checker.gd 可加载")

	# ---------- A. 语义化版本比较 ----------
	ck(UC.is_newer("1.34", "1.33"), "1.34 > 1.33")
	ck(UC.is_newer("1.34.1", "1.34"), "1.34.1 > 1.34")
	ck(UC.is_newer("1.29.2", "1.29.1"), "1.29.2 > 1.29.1")
	ck(UC.is_newer("v1.34", "1.33"), "前导 v 被忽略")
	ck(not UC.is_newer("1.33", "1.34"), "旧版本不提示")
	ck(not UC.is_newer("1.34", "1.34"), "同版本不提示")
	ck(not UC.is_newer("1.34.0", "1.34"), "补零等价不提示")
	ck(not UC.is_newer("", "1.34"), "空版本不提示")
	ck(not UC.is_newer("1.34", ""), "本地空版本不提示")
	ck(not UC.is_newer("abc", "1.34"), "非法远端版本不提示")

	# ---------- B. 双源解析 ----------
	var gh := '{"tag_name":"v1.34","body":"## 更新内容\\n\\n动态主菜单"}'
	var g: Dictionary = UC.parse_github(gh)
	ck(str(g.get("version", "")) == "v1.34" and str(g.get("notes", "")) == "## 更新内容\n\n动态主菜单", "GitHub Release 解析版本与公告")
	ck(UC.parse_github("not json").is_empty(), "GitHub 坏 JSON 安全返回空")
	ck(UC.parse_github('{"body":"x"}').is_empty(), "GitHub 缺 tag_name 返回空")
	var html := "版本：1.34                                (build 13)"
	var p: Dictionary = UC.parse_pgyer(html)
	ck(str(p.get("version", "")) == "1.34" and int(p.get("build", 0)) == 13, "蒲公英页面解析版本与 build")
	ck(UC.parse_pgyer("<html>无版本信息</html>").is_empty(), "蒲公英无版本安全返回空")

	# ---------- C. 响应判定与公告兜底 ----------
	var found: Dictionary = UC.evaluate(1, 200, gh, "1.33")
	ck(str(found.get("version", "")) == "1.34" and str(found.get("notes", "")) == "## 更新内容\n\n动态主菜单", "主源发现新版本并带公告")
	ck(str(found.get("url", "")) == UC.PGYER_PAGE, "跳转目标为蒲公英更新页")
	ck(UC.evaluate(1, 200, gh, "1.34").is_empty(), "本地已是最新时不提示")
	ck(UC.evaluate(1, 404, gh, "1.33").is_empty(), "HTTP 非 200 不提示")
	ck(UC.evaluate(1, 200, '{"tag_name":"v1.34","body":""}', "1.33").get("notes", "").contains("无需卸载旧版本"), "公告为空时给兜底说明")
	var pg_found: Dictionary = UC.evaluate(2, 200, html, "1.33")
	ck(str(pg_found.get("version", "")) == "1.34" and not str(pg_found.get("notes", "")).is_empty(), "备源蒲公英可独立提示")
	ck(UC.evaluate(2, 200, html, "1.34").is_empty(), "备源同版本不提示")

	# ---------- D. 组件契约与静态typed signal ----------
	var n = UC.new()
	root.add_child(n)
	ck(n.has_signal("update_found"), "声明 update_found signal")
	var sig: Array = n.get_signal_connection_list("update_found")
	ck(sig.is_empty(), "组件创建时不自动连接")
	ck(n._sources.size() == 2 and n._sources[0] == UC.GITHUB_API and n._sources[1] == UC.PGYER_PAGE, "主备双源顺序正确")
	ck(is_equal_approx(n._timer.wait_time, 6.0), "6 秒超时保护")
	ck(n.get("update_found") != null, "signal 参数已声明")
	n.dispose()
	n.queue_free()

	# ---------- E. main.gd 接线与坐标保护 ----------
	var m := FileAccess.get_file_as_string(MAIN_SRC)
	ck(m.contains('const UpdateChecker = preload("res://scripts/update_checker.gd")'), "main.gd 预加载检测组件")
	ck(m.contains("_start_update_check()") and m.contains("_on_update_found("), "main.gd 启动检测并接收公告")
	ck(m.contains("OS.shell_open(url)"), "前往更新跳转外部浏览器")
	ck(m.contains("_build_update_panel()"), "main.gd 构建公告面板")
	ck(m.contains("update_panel!=null and update_panel.visible"), "公告面板纳入菜单焦点屏蔽")
	ck(m.contains('"开始夜班", 84, 378, 386, 76'), "TAP_SOLO 对应按钮坐标未动")
	ck(m.contains('["序章    /    门诊楼", "第一章    /    住院楼"][idx], 40, 116 + idx * 84'), "TAP_FIRST_CHAPTER 对应按钮坐标未动")
	var vp_root: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var v := FileAccess.get_file_as_string(vp_root + "/../tools/droid/crashfix/verify_release.py")
	ck(v.contains("TAP_SOLO = (335, 452)") and v.contains("TAP_FIRST_CHAPTER = (318, 580)") and v.contains("TAP_CHAPTER1_ENTRY = (780, 372)"), "verify_release.py 三坐标保持")

	print("UPDATE_CHECKER_FAILURES=", fails)
	print("DONE")
	quit(1 if fails > 0 else 0)
