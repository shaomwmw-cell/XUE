## 版本更新检测组件（1.34.1）。
## 自包含 Node：主源 GitHub Release API（提供公告正文），备源蒲公英下载页（国内可达）。
## 只通过 typed signal 向上报告，不持有游戏状态、不访问父节点或兄弟节点。
extends Node

## 发现比本地更新的版本时发出一次。[param version] 为远端版本名，[param notes] 为更新公告，[param url] 为更新页地址。
signal update_found(version: String, notes: String, url: String)

const GITHUB_API: String = "https://api.github.com/repos/shaomwmw-cell/XUE/releases/latest"
const PGYER_PAGE: String = "https://www.pgyer.com/ybblfxb-android"
const TIMEOUT_SEC: float = 6.0

var _req: HTTPRequest
var _timer: Timer
var _local: String = ""
var _attempt: int = 0
var _done: bool = false
var _sources: Array[String] = [GITHUB_API, PGYER_PAGE]


func _ready() -> void:
	_req = HTTPRequest.new()
	_req.request_completed.connect(_on_completed)
	add_child(_req)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = TIMEOUT_SEC
	_timer.timeout.connect(_on_timeout)
	add_child(_timer)


## 启动一次异步检测；[param local_version] 来自 application/config/version。
func start(local_version: String) -> void:
	if not is_node_ready():
		await ready
	_local = local_version.strip_edges()
	_attempt = 0
	_done = false
	_try_next()


func dispose() -> void:
	_done = true
	if is_instance_valid(_req):
		_req.cancel_request()
	if is_instance_valid(_timer):
		_timer.stop()


## 语义化版本比较：忽略前导 v，按数字段逐段比较，缺段视为 0。
static func is_newer(remote: String, local: String) -> bool:
	var a: PackedInt32Array = _version_numbers(remote)
	var b: PackedInt32Array = _version_numbers(local)
	if a.is_empty() or b.is_empty():
		return false
	var n: int = maxi(a.size(), b.size())
	for i in n:
		var x: int = a[i] if i < a.size() else 0
		var y: int = b[i] if i < b.size() else 0
		if x != y:
			return x > y
	return false


static func _version_numbers(s: String) -> PackedInt32Array:
	var t: String = s.strip_edges().trim_prefix("v").trim_prefix("V")
	var out: PackedInt32Array = PackedInt32Array()
	var buf: String = ""
	for c in t:
		if c >= "0" and c <= "9":
			buf += c
		elif buf != "":
			out.append(int(buf))
			buf = ""
	if buf != "":
		out.append(int(buf))
	return out


## 解析 GitHub /releases/latest 响应，返回 version / notes。
static func parse_github(text: String) -> Dictionary:
	var j: Variant = JSON.parse_string(text)
	if typeof(j) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = j
	var tag: String = str(d.get("tag_name", "")).strip_edges()
	if tag.is_empty():
		return {}
	var notes: String = str(d.get("body", "")).strip_edges()
	return {"version": tag, "notes": notes}


## 解析蒲公英下载页 SSR 文本中的「版本：x.y (build N)」。
static func parse_pgyer(html: String) -> Dictionary:
	var re: RegEx = RegEx.new()
	re.compile("版本[：:]\\s*([0-9]+(?:\\.[0-9]+)+)\\s*\\(build\\s*(\\d+)\\)")
	var m: RegExMatch = re.search(html)
	if m == null:
		return {}
	return {"version": m.get_string(1), "build": int(m.get_string(2))}


func _try_next() -> void:
	if _done or _req == null:
		return
	if _attempt >= _sources.size():
		_timer.stop()
		return
	var target: String = _sources[_attempt]
	_attempt += 1
	_timer.start()
	_req.request(target, ["User-Agent: NightWard-UpdateCheck"], HTTPClient.METHOD_GET, "")


func _on_timeout() -> void:
	if _done or _req == null:
		return
	_req.cancel_request()
	_try_next()


## 纯函数：按来源序号判断响应是否构成「可提示的新版本」，返回 version / notes / url 或空字典。
static func evaluate(attempt: int, response_code: int, text: String, local: String) -> Dictionary:
	if response_code != 200:
		return {}
	var parsed: Dictionary = parse_github(text) if attempt == 1 else parse_pgyer(text)
	var ver: String = str(parsed.get("version", ""))
	if not is_newer(ver, local):
		return {}
	var notes: String = str(parsed.get("notes", "")).strip_edges()
	if notes.is_empty():
		notes = "新版本已发布，请前往下载页查看更新说明并覆盖安装（无需卸载旧版本，存档会保留）。"
	return {"version": ver.trim_prefix("v"), "notes": notes, "url": PGYER_PAGE}


func _on_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _done:
		return
	_timer.stop()
	if result == HTTPRequest.RESULT_SUCCESS:
		var found: Dictionary = evaluate(_attempt, response_code, body.get_string_from_utf8(), _local)
		if not found.is_empty():
			update_found.emit(str(found["version"]), str(found["notes"]), str(found["url"]))
			_done = true
			return
	_try_next()
