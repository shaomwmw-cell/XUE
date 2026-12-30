extends Node

# 局域网 2-4 人合作会话（房间号加入）。
# 固定挂 /root/NetSession，路径两端一致，@rpc 才能正确路由。
# 房间号由常驻 8787 服务登记，服务端把房主地址下发给加入者，
# 不需要 UDP 广播/组播，也不受路由器限制。

const GAME_PORT := 9000
const MAX_PLAYERS := 4
const KEEP_SEC := 20.0
const DEFAULT_SERVER := "http://10.105.83.88:8787"
# 1.16 异地联机：WebSocket 中转（tools/net/relay/server.js 托管发布的公网地址）。
# 房主与队友都只向外连中转服务，因此跨网络/手机流量也能用，不需要同一 WiFi 或端口映射。
# 部署：workbuddy_sites_deploy 发布 tools/net/relay → 分享链接带 sharecode，WS 地址为
#   wss://<域名>/ws?sharecode=<code>；可用 --net-relay-url= 或 user://patch/relay.cfg 覆盖。
# 1.17 双中转：优先用自购轻量云，连不上时自动回退到原云端中转（两边按同样顺序尝试，保证进同一台）。
const DEFAULT_RELAY := "ws://47.95.230.23:8790/ws"
const BACKUP_RELAY := "wss://nightward-relay.app.workbuddy.host/ws?sharecode=KM6CWJUBBQ"
const RELAY_TIMEOUT := 12.0
const RELAY_PING := 8.0
# 1.29.2：异地中转闪断后客端自动重连窗口，与 main.gd 的 SEAT_KEEP_MS 对齐。
const RECONNECT_SECONDS := 30.0
const RECONNECT_RETRY := 1.2

var active: bool = false
var is_host: bool = false
var room_code: String = ""
var my_id: int = 1
var server_version: int = -1
var mode: String = "room"          # room = 8787 房间号; direct = 纯局域网直连
var direct_addr: String = ""
# 1.15 联机可玩版：房主大厅选定章节、局域网 UDP 发现、新房主与状态同步回调。
var selected_chapter: int = 0
var on_peer_join: Callable = Callable()
var on_state: Callable = Callable()
var on_cmd: Callable = Callable()
var on_host_left: Callable = Callable()
var on_scan: Callable = Callable()
const LAN_PORT := 9001
var _lan: PacketPeerUDP = null
var _lan_clock: float = 0.0
var _scan: PacketPeerUDP = null
var _scan_left: float = 0.0
var _scan_rooms: Dictionary = {}

var on_interact: Callable = Callable()
var on_pose: Callable = Callable()
var on_event: Callable = Callable()
var on_members: Callable = Callable()
var on_room: Callable = Callable()

var _http: HTTPRequest
var _keep: float = 0.0
var _url: String = DEFAULT_SERVER
var _connected: bool = false
# 1.16 relay 模式状态
var relay_url: String = ""
var _ws: WebSocketPeer = null
var _ws_want: String = ""          # "create" / "join"
var _ws_code: String = ""
var _ws_sent: bool = false
var _ws_timeout: float = 0.0
var _ws_ping: float = 0.0
var _relay_ids: Array = []
var _relay_queue: Array = []
var _relay_idx: int = 0
# 1.29.2 自动重连状态：不调用 close()，保留 active / room_code 与上层重连凭据。
var _reconnect_left: float = 0.0
var _reconnect_wait: float = 0.0
var _reconnect_code: String = ""
var _reconnect_url: String = ""
var on_relay_rejoined: Callable = Callable()


static func get_session(tree: SceneTree) -> Node:
	var n := tree.root.get_node_or_null("NetSession")
	if n != null and is_instance_valid(n): return n
	var s: Node = (load("res://scripts/net_session.gd") as GDScript).new()
	s.name = "NetSession"
	tree.root.add_child(s)
	if not s.is_inside_tree():
		s.free()
		return null
	return s


func _ready() -> void:
	_url = _service_url()
	_http = HTTPRequest.new()
	_http.timeout = 4.0
	add_child(_http)
	var mp := get_multiplayer()
	if not mp.peer_connected.is_connected(_peer_in):
		mp.peer_connected.connect(_peer_in)
	if not mp.peer_disconnected.is_connected(_peer_out):
		mp.peer_disconnected.connect(_peer_out)
	if not mp.connected_to_server.is_connected(_peer_server):
		mp.connected_to_server.connect(_peer_server)
	if not mp.connection_failed.is_connected(_peer_fail):
		mp.connection_failed.connect(_peer_fail)
	if not mp.server_disconnected.is_connected(_server_gone):
		mp.server_disconnected.connect(_server_gone)


func _service_url() -> String:
	var c := ConfigFile.new()
	if c.load("user://patch/server.cfg") == OK:
		var s := str(c.get_value("update", "server", "")).strip_edges()
		if s != "": return s.rstrip("/")
	var f := FileAccess.open("res://patch_server.cfg", FileAccess.READ)
	if f != null:
		var s2 := f.get_as_text().strip_edges()
		f.close()
		if s2 != "" and not s2.begins_with("#"):
			return s2.rstrip("/")
	return DEFAULT_SERVER


func _local_version() -> int:
	# 测试钩子：PC 开发机 user://patch/version.cfg 可能残留旧热更版本号，可用 --net-version=N 强制对齐。
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--net-version="):
			return int(str(a).substr(14))
	var c := ConfigFile.new()
	if c.load("user://patch/version.cfg") != OK: return 0
	return int(c.get_value("update", "version", 0))


func _msg(s: String) -> void:
	if on_room.is_valid(): on_room.call(s)


# 位姿、调查和事件已经由房主转发。关闭引擎的第二层自动转发，
# 让同一轮离线的玩家只产生一次成员快照，避免向关闭中的 ENet 通道发包。
var direct_ids: Array = []

@rpc("authority","call_remote","reliable")
func net_members(ids: Array) -> void:
	if not active or mode == "relay" or is_host: return
	for id in direct_ids:
		if id != my_id and not ids.has(id) and on_pose.is_valid():
			on_pose.call(id,Vector3.ZERO,0.0,0.0,false,false,true)
	direct_ids = ids
	_members()

func _members() -> void:
	var ids: Array = []
	if active:
		if mode == "relay":
			for id in _relay_ids: ids.append(int(id))
		elif is_host:
			ids = _recipients(1)
			ids.append(1)
			ids.sort()
			for id in ids:
				if id != 1: rpc_id(id,"net_members",ids)
		elif not direct_ids.is_empty():
			ids = direct_ids.duplicate()
		else:
			ids.append(my_id)
		ids.sort()
	if on_members.is_valid(): on_members.call(room_code, ids, is_host)


func _peer_in(id: int) -> void:
	_connected = true
	_members()
	if is_host:
		_msg("队友加入（%d/4）" % (get_multiplayer().get_peers().size() + 1))
		if on_peer_join.is_valid(): on_peer_join.call(int(id))


func _server_gone() -> void:
	# 房主断开：清掉本端会话并让主程序退回菜单。
	_msg("房主已离开，联机结束")
	var cb := on_host_left
	close()
	if cb.is_valid(): cb.call()


func _peer_out(id: int) -> void:
	if on_pose.is_valid(): on_pose.call(int(id), Vector3.ZERO, 0.0, 0.0, false, false, true)
	# ENet 在同一轮 poll 中可能连续移除多名玩家。等通道清理完成后再广播成员状态。
	_members.call_deferred()


func _peer_server() -> void:
	_connected = true
	my_id = get_multiplayer().get_unique_id()
	if mode == "direct": _msg("已连上房主 " + direct_addr)
	else: _msg("已加入房间 " + room_code)
	_members()


func _peer_fail() -> void:
	close()
	_msg("连不上房主，检查是否同一 WiFi / 房间是否过期")


func _http_get(url: String) -> Dictionary:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_http.cancel_request()
		await get_tree().process_frame
	if _http.request(url) != OK: return {}
	var out: Array = await _http.request_completed
	if int(out[0]) != HTTPRequest.RESULT_SUCCESS or int(out[1]) != 200: return {}
	var j = JSON.parse_string((out[3] as PackedByteArray).get_string_from_utf8())
	if typeof(j) != TYPE_DICTIONARY: return {}
	return j


func local_ip() -> String:
	# 取一个可用于局域网直连的私有 IPv4，排除回环、链路本地与 IPv6。
	for a in IP.get_local_addresses():
		var s := str(a)
		if s.contains(":") or s.begins_with("127.") or s.begins_with("169.254."): continue
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
	return "127.0.0.1"


func host_direct() -> void:
	# 零依赖建房：不访问 8787，房主自己当服务器，队友输本机 IP 直连。
	close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(GAME_PORT, MAX_PLAYERS - 1) != OK:
		_msg("无法创建直连房间（9000 端口被占用）")
		return
	get_multiplayer().server_relay = false
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = true; _connected = true
	my_id = 1
	mode = "direct"
	room_code = ""
	direct_addr = local_ip()
	server_version = -1
	_start_lan()
	_msg("直连房间已开 · 同一 WiFi 的队友可在「附近房间」里看到，或输入 " + direct_addr)
	_members()


func join_direct(addr: String) -> void:
	var s := addr.strip_edges()
	if s == "":
		_msg("请输入房主 IP，例如 10.105.83.187"); return
	var host := s
	var port := GAME_PORT
	if s.contains(":"):
		var parts := s.split(":")
		host = str(parts[0]).strip_edges()
		port = int(str(parts[1]))
		if port <= 0 or port > 65535:
			_msg("端口无效"); return
	if host == "":
		_msg("地址无效"); return
	close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host, port) != OK:
		_msg("无法连接房主 " + host); return
	get_multiplayer().server_relay = false
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = false; _connected = false
	my_id = get_multiplayer().get_unique_id()
	mode = "direct"
	room_code = ""
	direct_addr = s
	server_version = -1
	_msg("正在直连 " + host + " …")
	_members()


func host_room() -> void:
	close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(GAME_PORT, MAX_PLAYERS - 1) != OK:
		_msg("无法创建房间（9000 端口被占用）")
		return
	get_multiplayer().server_relay = false
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = true; _connected = true
	my_id = 1
	mode = "room"
	var j := await _http_get(_url + "/room/create?port=" + str(GAME_PORT))
	if j.is_empty():
		_msg("房间服务未启动（电脑需运行 patch/server.py）")
		close(); return
	room_code = str(j.get("code", ""))
	server_version = int(j.get("version", -1))
	_keep = KEEP_SEC
	_msg("房间 " + room_code + " 已创建 · 把号码给队友")
	_members()


func join_room(code: String) -> void:
	code = code.strip_edges()
	if code.length() != 6 or not code.is_valid_int():
		_msg("请输入 6 位房间号")
		return
	close()
	var j := await _http_get(_url + "/room/join?code=" + code)
	if j.is_empty():
		_msg("房间不存在或已过期")
		return
	var v := int(j.get("version", -1))
	if v >= 0 and v != _local_version():
		_msg("版本不一致（房间 v%d / 本机 v%d），请重进游戏更新" % [v, _local_version()])
		return
	var host := str(j.get("host", ""))
	var port := int(j.get("port", GAME_PORT))
	if host == "":
		_msg("房间地址无效"); return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host, port) != OK:
		_msg("无法连接房主 " + host); return
	get_multiplayer().server_relay = false
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = false; _connected = false
	my_id = get_multiplayer().get_unique_id()
	mode = "room"
	room_code = code
	direct_addr = host
	server_version = v
	_msg("正在连接房间 " + code + " …")
	_members()


# ---- 1.16 异地联机：WebSocket 中转（房间号 6 位，跨网络） ----
# 返回按优先级排好的中转地址表：显式覆盖（CLI / cfg）只给一个；否则 [自有服务器, 云端备用]。
func _relay_urls() -> Array:
	var out: Array = []
	var ua := OS.get_cmdline_user_args()
	for i in ua.size():
		var a := str(ua[i])
		if a.begins_with("--net-relay-url="):
			var u := a.substr(a.find("=") + 1).strip_edges()
			if u != "": out.append(u)
		elif a == "--net-relay-url" and i + 1 < ua.size():
			var u2 := str(ua[i + 1]).strip_edges()
			if u2 != "": out.append(u2)
	# 1.29.2：支持重复 --net-relay-url= 指定主/备地址，便于验证回退；单个参数行为不变。
	if not out.is_empty(): return out
	var c := ConfigFile.new()
	if c.load("user://patch/relay.cfg") == OK:
		var s := str(c.get_value("relay", "url", "")).strip_edges()
		if s != "": return [s]
	var f := FileAccess.open("res://relay_server.cfg", FileAccess.READ)
	if f != null:
		var s2 := f.get_as_text().strip_edges()
		f.close()
		if s2 != "" and not s2.begins_with("#"):
			return [s2.rstrip("/") + ("" if s2.ends_with("/ws") else "/ws")]
	return [DEFAULT_RELAY, BACKUP_RELAY]


func _relay_url() -> String:
	var us := _relay_urls()
	return str(us[0]) if us.size() > 0 else DEFAULT_RELAY


func host_relay() -> void:
	close()
	_relay_open("create", "")


func join_relay(code: String) -> void:
	code = code.strip_edges()
	if code.length() != 6 or not code.is_valid_int():
		_msg("请输入 6 位房间号")
		return
	close()
	_relay_open("join", code)


func _relay_open(kind: String, code: String) -> void:
	var urls := _relay_urls()
	if urls.is_empty():
		_msg("中转服务器地址未配置")
		return
	_relay_queue = urls
	_relay_idx = 0
	_ws_want = kind
	_ws_code = code
	_relay_try()


# 连当前候选地址；连接失败/超时后由 _relay_next() 依次回退到备用。
func _relay_try() -> void:
	if _relay_idx >= _relay_queue.size():
		_msg("中转服务器地址未配置")
		return
	_relay_connect(str(_relay_queue[_relay_idx]), RELAY_TIMEOUT, true)


func _relay_connect(url: String, timeout_s: float, allow_fallback: bool) -> void:
	if url == "" or not (url.begins_with("ws://") or url.begins_with("wss://")):
		if allow_fallback and _relay_next(): return
		_msg("中转服务器地址未配置")
		return
	relay_url = url
	_ws = WebSocketPeer.new()
	_ws_sent = false
	_ws_timeout = timeout_s
	_ws_ping = 0.0
	var err := _ws.connect_to_url(url)
	if err != OK:
		if allow_fallback and _relay_next(): return
		_msg("无法连接中转服务器（错误 %d）" % err)
		_ws = null
		return
	if _reconnect_left > 0.0:
		_msg("与中转断开，正在重连房间 " + _ws_code + " …")
	else:
		_msg("正在创建异地房间…" if _ws_want == "create" else "正在连接房间 " + _ws_code + " …")
	print("[NET] relay connect ", url, " (", _ws_want, " ", _ws_code, ")")


# 1.29.2：非房主在 WS 意外关闭时进入 30 秒自动重连，不 close()、不清房间号与席位凭据。
func _start_reconnect() -> bool:
	var u := relay_url
	if u == "":
		var us := _relay_urls()
		if not us.is_empty(): u = str(us[0])
	if u == "" or room_code == "": return false
	_reconnect_url = u
	_reconnect_code = room_code
	_reconnect_left = RECONNECT_SECONDS
	_reconnect_wait = 0.4
	_ws = null
	_ws_want = "join"
	_ws_code = room_code
	_relay_ids = [1]
	_msg("与中转服务器断开，正在自动重连…（30 秒内保留原席位）")
	print("[NET] relay reconnect start ", u, " room ", room_code)
	return true


func _relay_next() -> bool:
	if _relay_idx + 1 >= _relay_queue.size():
		return false
	_relay_idx += 1
	print("[NET] relay fallback -> ", str(_relay_queue[_relay_idx]))
	_relay_try()
	return true


func _relay_send_raw(o: Dictionary) -> void:
	if _ws == null: return
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN: return
	_ws.send_text(JSON.stringify(o))


func _relay_send(d: Array, to_id: int = 0) -> void:
	var o := {"op": "msg", "d": d}
	if to_id > 0: o["to"] = to_id
	_relay_send_raw(o)


func _tick_relay(dt: float) -> void:
	if _reconnect_left > 0.0:
		_reconnect_left -= dt
		if _reconnect_left <= 0.0:
			_reconnect_left = 0.0
			_reconnect_code = ""; _reconnect_url = ""
			_ws = null
			var cb2 := on_host_left
			close()
			print("[NET] relay reconnect timeout")
			_msg("重连超时（30 秒），联机结束")
			if cb2.is_valid(): cb2.call()
			return
		_reconnect_wait -= dt
		if _ws == null and _reconnect_wait <= 0.0:
			_reconnect_wait = RECONNECT_RETRY
			_relay_connect(_reconnect_url, 3.0, false)
			return
	if _ws == null: return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_CONNECTING:
		_ws_timeout -= dt
		if _ws_timeout <= 0.0:
			print("[NET] relay connect timeout")
			if _reconnect_left > 0.0:
				_ws = null
				_reconnect_wait = 0.6
				return
			if _relay_next(): return
			close()
			_msg("连接中转服务器超时，请检查网络后重试")
		return
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_sent:
			_ws_sent = true
			if _ws_want == "create":
				_relay_send_raw({"op": "create", "v": _local_version(), "ch": selected_chapter})
			else:
				_relay_send_raw({"op": "join", "code": _ws_code, "v": _local_version()})
		_ws_ping -= dt
		if _ws_ping <= 0.0:
			_ws_ping = RELAY_PING
			_relay_send_raw({"op": "ping"})
		while _ws != null and _ws.get_available_packet_count() > 0:
			var txt := _ws.get_packet().get_string_from_utf8()
			_on_relay_text(txt)
		return
	if st == WebSocketPeer.STATE_CLOSED:
		var was_active := active and mode == "relay"
		var was_host := is_host
		var cb := on_host_left
		print("[NET] relay ws closed active=", was_active, " host=", was_host)
		if was_active and not was_host and _start_reconnect(): return
		if not was_active and _relay_next(): return
		close()
		if was_active and not was_host:
			_msg("与中转服务器断开，联机结束")
			if cb.is_valid(): cb.call()
		elif was_active:
			if cb.is_valid(): cb.call()
			_msg("与中转服务器断开，房间已关闭")
		else:
			_msg("连不上中转服务器，请检查网络后重试")


func _on_relay_text(txt: String) -> void:
	var j = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY: return
	var op := str(j.get("op", ""))
	if op == "created":
		active = true; is_host = true; my_id = 1
		mode = "relay"; room_code = str(j.get("code", "")); direct_addr = relay_url
		server_version = -1
		_relay_ids.clear()
		for v in j.get("members", []): _relay_ids.append(int(v))
		_relay_ids.sort()
		print("[NET] relay room created ", room_code, " @ ", relay_url)
		_msg("房间 " + room_code + " 已创建 · 把 6 位房间号发给朋友，异地也能加入")
		_members()
	elif op == "joined":
		var rejoined := _reconnect_left > 0.0
		_reconnect_left = 0.0; _reconnect_code = ""; _reconnect_url = ""
		active = true; is_host = false; my_id = int(j.get("id", 2))
		mode = "relay"; room_code = str(j.get("code", "")); direct_addr = relay_url
		server_version = -1
		_relay_ids.clear()
		for v in j.get("members", []): _relay_ids.append(int(v))
		_relay_ids.sort()
		print("[NET] relay joined ", room_code, " as ", my_id, " rejoined=", rejoined)
		_msg("已重连回房间 " + room_code + "（恢复原席位）" if rejoined else "已加入房间 " + room_code + "（异地中转）")
		if rejoined and on_relay_rejoined.is_valid(): on_relay_rejoined.call()
		_members()
	elif op == "members":
		_relay_ids.clear()
		for v in j.get("members", []): _relay_ids.append(int(v))
		_relay_ids.sort()
		var joined := int(j.get("joined", 0))
		if is_host and joined > 0 and joined != my_id:
			_msg("队友加入（%d/4）" % _relay_ids.size())
			if on_peer_join.is_valid(): on_peer_join.call(joined)
		_members()
	elif op == "msg":
		var from := int(j.get("from", 0))
		var d = j.get("d", null)
		if from > 0 and d is Array:
			_relay_dispatch(from, d)
	elif op == "left":
		var lid := int(j.get("id", 0))
		_relay_ids.clear()
		for v in j.get("members", []): _relay_ids.append(int(v))
		_relay_ids.sort()
		if lid > 0 and on_pose.is_valid():
			on_pose.call(lid, Vector3.ZERO, 0.0, 0.0, false, false, true)
		_members()
	elif op == "host_left":
		var cb := on_host_left
		_msg("房主已离开，联机结束")
		close()
		if cb.is_valid(): cb.call()
	elif op == "err":
		print("[NET] relay err: ", str(j.get("msg", "")))
		_msg(str(j.get("msg", "连接被拒绝")))
		close()


func _relay_dispatch(from: int, d: Array) -> void:
	var kind := str(d[0]) if d.size() > 0 else ""
	if kind == "pose":
		if d.size() >= 8 and on_pose.is_valid():
			on_pose.call(from, Vector3(float(d[1]), float(d[2]), float(d[3])), float(d[4]), float(d[5]), bool(d[6]), bool(d[7]), false, str(d[8]) if d.size() >= 9 else "default", bool(d[9]) if d.size() > 9 else false)
	elif kind == "inter":
		if d.size() >= 8 and on_interact.is_valid():
			on_interact.call(from, Vector3(float(d[1]), float(d[2]), float(d[3])), Vector3(float(d[4]), float(d[5]), float(d[6])), float(d[7]))
	elif kind == "event":
		if d.size() >= 3 and on_event.is_valid():
			on_event.call(from, str(d[1]), str(d[2]))
	elif kind == "start" and from == 1:
		if d.size() >= 2 and on_event.is_valid():
			on_event.call(1, "start", str(int(d[1])))
	elif kind == "cmd" and from == 1:
		if d.size() >= 3 and on_cmd.is_valid():
			on_cmd.call(str(d[1]), str(d[2]))
	elif kind == "state" and from == 1:
		if d.size() >= 3 and typeof(d[2]) == TYPE_DICTIONARY and on_state.is_valid():
			on_state.call(int(d[1]), d[2])


func close() -> void:
	_stop_lan()
	_stop_scan()
	if _ws != null:
		var w := _ws
		_ws = null
		w.close()
	_relay_ids.clear()
	direct_ids.clear()
	_reconnect_left = 0.0; _reconnect_wait = 0.0
	_reconnect_code = ""; _reconnect_url = ""
	_relay_queue.clear(); _relay_idx = 0
	_ws_want = ""; _ws_code = ""; _ws_sent = false
	var was_active := active
	if active and is_host and mode == "room" and room_code != "":
		_http_get(_url + "/room/close?code=" + room_code)
	active = false; is_host = false; _connected = false
	room_code = ""; my_id = 1; server_version = -1
	mode = "room"; direct_addr = ""
	if was_active and is_inside_tree():
		var mp := get_multiplayer()
		if mp != null and mp.multiplayer_peer is ENetMultiplayerPeer:
			var peer := mp.multiplayer_peer
			mp.multiplayer_peer = OfflineMultiplayerPeer.new()
			peer.close()
	_members()


func _process(dt: float) -> void:
	_tick_relay(dt)
	if _lan != null:
		_lan_clock -= dt
		if _lan_clock <= 0.0:
			_lan_clock = 1.0
			_broadcast_lan()
	_tick_scan(dt)
	if not active or not is_host or mode != "room" or room_code == "": return
	_keep -= dt
	if _keep <= 0.0:
		_keep = KEEP_SEC
		_http_get(_url + "/room/keep?code=" + room_code)


# ---- 1.15 局域网发现：房主每秒广播一条房间信息，客端「刷新附近房间」监听约 2.4 秒 ----
func _start_lan() -> void:
	_stop_lan()
	_lan = PacketPeerUDP.new()
	if _lan.bind(0) != OK:
		_lan = null
		return
	_lan.set_broadcast_enabled(true)
	_lan_clock = 0.0


func _stop_lan() -> void:
	if _lan != null:
		_lan.close()
		_lan = null


func _broadcast_lan() -> void:
	if _lan == null or not is_host: return
	var pkt := JSON.stringify({
		"nw": 1, "addr": direct_addr, "port": GAME_PORT,
		"ch": selected_chapter, "n": 1 + get_multiplayer().get_peers().size(),
		"v": _local_version()
	}).to_utf8_buffer()
	for target in ["255.255.255.255", "127.0.0.1"]:
		_lan.set_dest_address(target, LAN_PORT)
		_lan.put_packet(pkt)


func scan_lan(seconds: float = 2.4) -> void:
	_stop_scan()
	_scan = PacketPeerUDP.new()
	if _scan.bind(LAN_PORT) != OK:
		_scan = null
		_msg("搜索失败：端口被占用，请直接输入房主 IP")
		if on_scan.is_valid(): on_scan.call([])
		return
	_scan_rooms.clear()
	_scan_left = seconds
	_msg("正在搜索同一 WiFi 下的房间…")


func _stop_scan() -> void:
	if _scan != null:
		_scan.close()
		_scan = null
	_scan_left = 0.0


func _tick_scan(dt: float) -> void:
	if _scan == null: return
	while _scan.get_available_packet_count() > 0:
		var txt := _scan.get_packet().get_string_from_utf8()
		var j = JSON.parse_string(txt)
		if j is Dictionary and int(j.get("nw", 0)) == 1:
			var a := str(j.get("addr", ""))
			if a != "": _scan_rooms[a] = j
	_scan_left -= dt
	if _scan_left <= 0.0:
		var rooms: Array = _scan_rooms.values()
		rooms.sort_custom(func(a, b): return str(a.get("addr", "")) < str(b.get("addr", "")))
		_stop_scan()
		if on_scan.is_valid(): on_scan.call(rooms)


# ---- 离散交互事件：确定性世界 + 事件广播 ----
# 各端用「发起者当时的位置/视线」执行同一 world.interact，
# 世界构建是确定性的，因此状态自然收敛，无需同步整张状态表。

func _recipients(sender: int) -> Array[int]:
	var ids: Array[int] = []
	var mp := get_multiplayer()
	var enet := mp.multiplayer_peer as ENetMultiplayerPeer
	if enet == null: return ids
	for id in mp.get_peers():
		if id == sender: continue
		var peer := enet.get_peer(id)
		if peer != null and peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
			ids.append(id)
	return ids

func send_interact(p: Vector3, d: Vector3, e: float) -> void:
	if not active: return
	_apply_interact(my_id, p, d, e)
	if mode == "relay":
		_relay_send(["inter", p.x, p.y, p.z, d.x, d.y, d.z, e])
		return
	rpc_id(0 if is_host else 1, "net_interact", my_id, p, d, e)


@rpc("any_peer", "call_remote", "reliable")
func net_interact(sender: int, p: Vector3, d: Vector3, e: float) -> void:
	if is_host:
		sender = get_multiplayer().get_remote_sender_id()
	elif get_multiplayer().get_remote_sender_id() != 1:
		return
	_apply_interact(sender, p, d, e)
	if is_host and mode != "relay":
		for id in _recipients(sender):
			rpc_id(id, "net_interact", sender, p, d, e)


func _apply_interact(sender: int, p: Vector3, d: Vector3, e: float) -> void:
	if on_interact.is_valid(): on_interact.call(sender, p, d, e)


# ---- 位姿（10Hz，unreliable） ----
func send_pose(p: Vector3, yaw: float, pitch: float, flash: bool, crouch: bool, skin: String = "default", airborne := false) -> void:
	if not active: return
	if mode == "relay":
		_relay_send(["pose", p.x, p.y, p.z, yaw, pitch, flash, crouch, skin, airborne])
		return
	rpc_id(0 if is_host else 1, "net_pose", my_id, p, yaw, pitch, flash, crouch, skin, airborne)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func net_pose(sender: int, p: Vector3, yaw: float, pitch: float, flash: bool, crouch: bool, skin: String = "default", airborne := false) -> void:
	if is_host:
		sender = get_multiplayer().get_remote_sender_id()
	elif get_multiplayer().get_remote_sender_id() != 1:
		return
	if on_pose.is_valid(): on_pose.call(sender, p, yaw, pitch, flash, crouch, false, skin, airborne)
	if is_host and mode != "relay":
		for id in _recipients(sender):
			rpc_id(id, "net_pose", sender, p, yaw, pitch, flash, crouch, skin, airborne)


# ---- 通用事件（惊吓 / 字幕 / 通关） ----
func send_event(kind: String, text: String) -> void:
	if not active: return
	if mode == "relay":
		_relay_send(["event", kind, text])
		return
	rpc_id(0 if is_host else 1, "net_event", my_id, kind, text)


@rpc("any_peer", "call_remote", "reliable")
func net_event(sender: int, kind: String, text: String) -> void:
	if is_host:
		sender = get_multiplayer().get_remote_sender_id()
	elif get_multiplayer().get_remote_sender_id() != 1:
		return
	if on_event.is_valid(): on_event.call(sender, kind, text)
	if kind in ["haunt_request","shift_use","ping","leave"]: return
	if is_host and mode != "relay":
		for id in _recipients(sender):
			rpc_id(id, "net_event", sender, kind, text)


func start_game() -> void:
	if active and is_host:
		if mode == "relay":
			_relay_send(["start", selected_chapter])
			if on_event.is_valid(): on_event.call(1, "start", str(selected_chapter))
			return
		rpc("net_start", selected_chapter)
	else:
		_msg("只有房主可以开始夜班")


@rpc("authority", "call_local", "reliable")
func net_start(ch: int = 0) -> void:
	if on_event.is_valid(): on_event.call(1, "start", str(ch))


# 1.15：房主 → 全体指令（大厅换章节等）；call_remote 避免房主本地重复执行。
func send_cmd(cmd: String, arg: String) -> void:
	if not (active and is_host): return
	if mode == "relay":
		_relay_send(["cmd", cmd, arg])
		return
	rpc("net_cmd", cmd, arg)


@rpc("authority", "call_remote", "reliable")
func net_cmd(cmd: String, arg: String) -> void:
	if on_cmd.is_valid(): on_cmd.call(cmd, arg)


# 1.15：中途加入 / 对齐进度——房主把当前章节与快照发给指定队友。
func send_state_to(peer_id: int, ch: int, data: Dictionary) -> void:
	if not (active and is_host): return
	if mode == "relay":
		_relay_send(["state", ch, data], peer_id)
		return
	rpc_id(peer_id, "net_state", ch, data)


@rpc("authority", "call_remote", "reliable")
func net_state(ch: int, data: Dictionary) -> void:
	if on_state.is_valid(): on_state.call(ch, data)
