extends Control

# 启动更新器：点开游戏时先检查局域网补丁，只下载变化过的资源包，
# 挂载后用 ProjectSettings.load_resource_pack 覆盖 APK 内的 res:// 文件。
# 本文件与 boot.tscn 不参与补丁更新，保持极小且稳定。

const CFG_NAME := "patch_server.cfg"
const DIR := "user://patch"
const VERSION_FILE := "user://patch/version.cfg"
const SERVER_CFG := "user://patch/server.cfg"
const DEFAULT_SERVER := "http://10.105.83.88:8787"
const MENU := "res://scenes/menu.tscn"

var local_v: int = 0
var server: String = DEFAULT_SERVER
var status: Label
var bar: ProgressBar
var http: HTTPRequest
var server_box: HBoxContainer
var server_edit: LineEdit
var entered: bool = false
var enter_pending: bool = false


func _ready() -> void:
	_build_ui()
	DirAccess.make_dir_recursive_absolute(DIR)
	server = _server_url()
	local_v = _read_version()
	# 即使离线，也要把已下载的补丁按顺序挂上，否则会退回 APK 内的旧内容。
	_mount_patches(1, local_v)
	_check_update()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.039, 0.027, 0.027, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	var title := Label.new()
	title.text = "夜班病历 · 回魂夜"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	box.add_child(title)
	status = Label.new()
	status.text = "正在检查更新…"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 20)
	status.add_theme_color_override("font_color", Color(0.62, 0.60, 0.56))
	status.mouse_filter = Control.MOUSE_FILTER_STOP
	status.gui_input.connect(_on_status_tap)
	box.add_child(status)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(560, 12)
	bar.max_value = 1.0
	bar.value = 0.0
	bar.show_percentage = false
	box.add_child(bar)
	server_box = HBoxContainer.new()
	server_box.alignment = BoxContainer.ALIGNMENT_CENTER
	server_edit = LineEdit.new()
	server_edit.custom_minimum_size = Vector2(390, 46)
	server_edit.placeholder_text = "http://电脑IP:8787"
	server_box.add_child(server_edit)
	var btn := Button.new()
	btn.text = "连接"
	btn.custom_minimum_size = Vector2(110, 46)
	btn.pressed.connect(_save_server)
	server_box.add_child(btn)
	server_box.hide()
	box.add_child(server_box)
	http = HTTPRequest.new()
	http.timeout = 4.0
	add_child(http)


func _on_status_tap(ev: InputEvent) -> void:
	var tap: bool = false
	if ev is InputEventScreenTouch: tap = ev.pressed
	elif ev is InputEventMouseButton: tap = ev.pressed
	if tap: _show_server_input()


func _show_server_input() -> void:
	enter_pending = false
	server_edit.text = server
	server_box.show()


func _save_server() -> void:
	var s := server_edit.text.strip_edges().rstrip("/")
	if s == "": return
	if not s.begins_with("http://") and not s.begins_with("https://"):
		s = "http://" + s
	var c := ConfigFile.new()
	c.set_value("update", "server", s)
	c.save(SERVER_CFG)
	server = s
	server_box.hide()
	_set_status("重新检查更新…", 0.0)
	_check_update()


func _server_url() -> String:
	# 优先读 user:// 覆盖（IP 变了可手填），其次读 res:// 默认地址
	# （默认地址本身也能被打进补丁包更新）。
	var c := ConfigFile.new()
	if c.load(SERVER_CFG) == OK:
		var s := str(c.get_value("update", "server", "")).strip_edges()
		if s != "": return s.rstrip("/")
	var f := FileAccess.open("res://" + CFG_NAME, FileAccess.READ)
	if f != null:
		var s2 := f.get_as_text().strip_edges()
		f.close()
		if s2 != "" and not s2.begins_with("#"):
			return s2.rstrip("/")
	return DEFAULT_SERVER


func _read_version() -> int:
	var c := ConfigFile.new()
	if c.load(VERSION_FILE) != OK: return 0
	return clampi(int(c.get_value("update", "version", 0)), 0, 9999)


func _write_version(v: int) -> void:
	local_v = v
	var c := ConfigFile.new()
	c.set_value("update", "version", v)
	c.save(VERSION_FILE)


func _patch_path(v: int) -> String:
	return DIR + "/patch_%d.pck" % v


func _mount_patches(a: int, b: int) -> int:
	var mounted := 0
	for v in range(a, b + 1):
		var p := _patch_path(v)
		if not FileAccess.file_exists(p):
			push_warning("patch missing: " + p)
			continue
		if ProjectSettings.load_resource_pack(p, true):
			mounted += 1
		else:
			push_warning("patch mount failed: " + p)
	return mounted


func _set_status(s: String, ratio: float = -1.0) -> void:
	status.text = s
	if ratio >= 0.0: bar.value = ratio


func _request(url: String, target: String = "") -> Array:
	if http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		http.cancel_request()
		await get_tree().process_frame
	http.download_file = target
	var err := http.request(url)
	if err != OK:
		return [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray()]
	var out: Array = await http.request_completed
	return [int(out[0]), int(out[1]), out[3]]


func _later_enter(delay: float) -> void:
	enter_pending = true
	await get_tree().create_timer(delay).timeout
	if enter_pending: _enter()


func _offline(msg: String) -> void:
	_set_status(msg + " · 点文字可改更新地址", 1.0)
	_later_enter(2.5)


func _check_update() -> void:
	if entered: return
	var r := await _request(server + "/manifest.json")
	if entered: return
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		_offline("离线 · 使用已安装版本 v%d" % local_v)
		return
	var txt := (r[2] as PackedByteArray).get_string_from_utf8()
	var j = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		_offline("更新清单无效")
		return
	var remote_v: int = int(j.get("version", 0))
	if remote_v <= local_v:
		_set_status("已是最新 v%d" % local_v, 1.0)
		_later_enter(0.35)
		return
	var recs: Dictionary = {}
	for it in j.get("patches", []):
		recs[int(it.get("v", 0))] = it
	for v in range(local_v + 1, remote_v + 1):
		if not recs.has(v):
			_offline("更新链断裂（缺 v%d）" % v)
			return
		var rec: Dictionary = recs[v]
		var fn := str(rec.get("file", "patch_%d.pck" % v))
		var want := str(rec.get("sha256", ""))
		var size := int(rec.get("size", 0))
		_set_status("下载更新 v%d/%d · %s" % [v, remote_v, _size_text(size)], 0.02)
		var dst := _patch_path(v)
		var tmp := dst + ".tmp"
		var d := await _request(server + "/" + fn, tmp)
		if entered: return
		if d[0] != HTTPRequest.RESULT_SUCCESS or d[1] != 200:
			_offline("更新下载失败 · 保留 v%d" % local_v)
			return
		if want != "" and FileAccess.get_sha256(tmp) != want:
			DirAccess.remove_absolute(tmp)
			_offline("更新校验失败 · 保留 v%d" % local_v)
			return
		DirAccess.remove_absolute(dst)
		if DirAccess.rename_absolute(tmp, dst) != OK:
			_offline("更新写入失败 · 保留 v%d" % local_v)
			return
		_write_version(v)
		ProjectSettings.load_resource_pack(dst, true)
		_set_status("已更新至 v%d" % v, 1.0)
	_later_enter(0.45)


func _size_text(n: int) -> String:
	if n < 1024: return "%d B" % n
	if n < 1048576: return "%.1f KB" % (float(n) / 1024.0)
	return "%.1f MB" % (float(n) / 1048576.0)


func _enter() -> void:
	if entered: return
	entered = true
	enter_pending = false
	get_tree().change_scene_to_file(MENU)
