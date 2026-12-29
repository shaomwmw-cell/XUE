extends Node

# 局域网 2-4 人合作会话（房间号加入）。
# 固定挂 /root/NetSession，路径两端一致，@rpc 才能正确路由。
# 房间号由常驻 8787 服务登记，服务端把房主地址下发给加入者，
# 不需要 UDP 广播/组播，也不受路由器限制。

const GAME_PORT := 9000
const MAX_PLAYERS := 4
const KEEP_SEC := 20.0
const DEFAULT_SERVER := "http://10.105.83.88:8787"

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
	var c := ConfigFile.new()
	if c.load("user://patch/version.cfg") != OK: return 0
	return int(c.get_value("update", "version", 0))


func _msg(s: String) -> void:
	if on_room.is_valid(): on_room.call(s)


func _members() -> void:
	var ids: Array = []
	if active:
		for id in get_multiplayer().get_peers(): ids.append(int(id))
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
	_members()


func _peer_server() -> void:
	_connected = true
	my_id = get_multiplayer().get_unique_id()
	if mode == "direct": _msg("已连上房主 " + direct_addr)
	else: _msg("已加入房间 " + room_code)
	_members()


func _peer_fail() -> void:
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
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = false; _connected = false
	my_id = get_multiplayer().get_unique_id()
	mode = "direct"
	room_code = ""
	direct_addr = host
	server_version = -1
	_msg("正在直连 " + host + " …")
	_members()


func host_room() -> void:
	close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(GAME_PORT, MAX_PLAYERS - 1) != OK:
		_msg("无法创建房间（9000 端口被占用）")
		return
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
	get_multiplayer().multiplayer_peer = peer
	active = true; is_host = false; _connected = false
	my_id = get_multiplayer().get_unique_id()
	mode = "room"
	room_code = code
	direct_addr = host
	server_version = v
	_msg("正在连接房间 " + code + " …")
	_members()


func close() -> void:
	_stop_lan()
	_stop_scan()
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

func send_interact(p: Vector3, d: Vector3, e: float) -> void:
	if not active: return
	_apply_interact(my_id, p, d, e)
	rpc("net_interact", my_id, p, d, e)


@rpc("any_peer", "call_remote", "reliable")
func net_interact(sender: int, p: Vector3, d: Vector3, e: float) -> void:
	_apply_interact(sender, p, d, e)
	if is_host:
		for id in get_multiplayer().get_peers():
			if int(id) != sender:
				rpc_id(int(id), "net_interact", sender, p, d, e)


func _apply_interact(sender: int, p: Vector3, d: Vector3, e: float) -> void:
	if on_interact.is_valid(): on_interact.call(sender, p, d, e)


# ---- 位姿（10Hz，unreliable） ----
func send_pose(p: Vector3, yaw: float, pitch: float, flash: bool, crouch: bool) -> void:
	if not active: return
	rpc("net_pose", my_id, p, yaw, pitch, flash, crouch)


@rpc("any_peer", "call_remote", "unreliable")
func net_pose(sender: int, p: Vector3, yaw: float, pitch: float, flash: bool, crouch: bool) -> void:
	if on_pose.is_valid(): on_pose.call(sender, p, yaw, pitch, flash, crouch, false)
	if is_host:
		for id in get_multiplayer().get_peers():
			if int(id) != sender:
				rpc_id(int(id), "net_pose", sender, p, yaw, pitch, flash, crouch)


# ---- 通用事件（惊吓 / 字幕 / 通关） ----
func send_event(kind: String, text: String) -> void:
	if not active: return
	rpc("net_event", my_id, kind, text)


@rpc("any_peer", "call_remote", "reliable")
func net_event(sender: int, kind: String, text: String) -> void:
	if on_event.is_valid(): on_event.call(sender, kind, text)
	if is_host:
		for id in get_multiplayer().get_peers():
			if int(id) != sender:
				rpc_id(int(id), "net_event", sender, kind, text)


func start_game() -> void:
	if active and is_host:
		rpc("net_start", selected_chapter)
	else:
		_msg("只有房主可以开始夜班")


@rpc("authority", "call_local", "reliable")
func net_start(ch: int = 0) -> void:
	if on_event.is_valid(): on_event.call(1, "start", str(ch))


# 1.15：房主 → 全体指令（大厅换章节等）；call_remote 避免房主本地重复执行。
func send_cmd(cmd: String, arg: String) -> void:
	if not (active and is_host): return
	rpc("net_cmd", cmd, arg)


@rpc("authority", "call_remote", "reliable")
func net_cmd(cmd: String, arg: String) -> void:
	if on_cmd.is_valid(): on_cmd.call(cmd, arg)


# 1.15：中途加入 / 对齐进度——房主把当前章节与快照发给指定队友。
func send_state_to(peer_id: int, ch: int, data: Dictionary) -> void:
	if not (active and is_host): return
	rpc_id(peer_id, "net_state", ch, data)


@rpc("authority", "call_remote", "reliable")
func net_state(ch: int, data: Dictionary) -> void:
	if on_state.is_valid(): on_state.call(ch, data)
