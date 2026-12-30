extends SceneTree
# 1.29.2 异地断线实测：双端经真实 WebSocket 联机，外部由 /debug/netem 踢掉非房主连接，
# 逐端断言 30 秒席位保留、短期凭据 rejoin、state_seq 不回退与进度不丢失。
# 用法：-- host --net-relay-url=ws://... / -- join --net-relay-url=ws://... <code>
var game
var failures := 0
var host := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	if not ok: failures += 1

func run() -> void:
	var args := OS.get_cmdline_user_args()
	host = args.has("host")
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var net = game.net
	if host:
		net.host_relay()
		while not net.active: await process_frame
		print("HOST_READY ", net.room_code)
		while net._relay_ids.size() < 2: await process_frame
		await create_timer(0.5).timeout
		net.start_game()
	else:
		net.join_relay(args[-1])
	while not game.in_game or game.loading_busy: await process_frame
	while game.remote_players.is_empty(): await process_frame
	game.player.input_enabled = false
	var seat0: int = int(game.my_seat)
	var token0: String = str(game.my_token)
	var seq0: int = int(game.state_seq)
	var members0: Array = game.member_ids.duplicate()
	print("STATE_BEFORE seat=", seat0, " token_len=", token0.length(), " seq=", seq0, " members=", members0)
	check(members0.has(1) and members0.has(2), "开局双端成员 [1,2]")
	print("READY_FOR_DROP")

	var deadline := Time.get_ticks_msec() + 25000
	if host:
		# 房主：先看到成员离开，确认席位被保留，再等到同一席位回归。
		var saw_leave := false
		var reserved_at_leave: int = 0
		while Time.get_ticks_msec() < deadline:
			if game.member_ids.size() == 1 and not saw_leave:
				saw_leave = true
				reserved_at_leave = int(game.seat_reserved.get(2, 0))
				print("HOST_SAW_LEFT reserved_until=", reserved_at_leave, " seq=", game.state_seq)
			if saw_leave and game.member_ids.size() >= 2: break
			await process_frame
		# members 广播先于客端 rejoin 事件到达，需再等一小段让房主完成席位绑定。
		var bind_deadline := Time.get_ticks_msec() + 6000
		while Time.get_ticks_msec() < bind_deadline and int(game.conn_by_seat.get(2, 0)) <= 0:
			await process_frame
		print("HOST_BOUND conn_by_seat=", game.conn_by_seat, " seat_tokens=", game.seat_tokens.keys())
		check(saw_leave, "房主收到成员离席")
		check(reserved_at_leave > Time.get_ticks_msec(), "席位 2 进入 30 秒保留窗口")
		check(game.member_ids.size() >= 2, "队友 30 秒内回到房间")
		check(int(game.conn_by_seat.get(2, 0)) > 0, "新房客连接已绑定回席位 2")
		check(int(game.state_seq) >= seq0, "房主 state_seq 不回退")
		check(game.seat_tokens.has(2), "席位凭据仍在")
		check(game.in_game, "房主仍在游戏中（未被误判房主离开）")
	else:
		# 客端：观察自动重连窗口开启→关闭，且席位/凭据/序号/进度保持。
		var saw_reconnect := false
		while Time.get_ticks_msec() < deadline:
			if float(net.get("_reconnect_left")) > 0.0: saw_reconnect = true
			if saw_reconnect and float(net.get("_reconnect_left")) <= 0.0 and bool(net.active): break
			await process_frame
		check(saw_reconnect, "WS 断开后进入 30 秒自动重连窗口")
		check(bool(net.active) and str(net.room_code) != "", "自动重连成功且房间号保留")
		check(int(game.my_seat) == seat0, "席位号保持 " + str(seat0))
		check(str(game.my_token) == token0 and token0.length() > 0, "短期重连凭据未丢失")
		check(int(game.state_seq) >= seq0, "客端 state_seq 不回退")
		check(game.in_game, "客端未退回主菜单（不误触发 host_left）")
		check(game.member_ids.has(1) and game.member_ids.has(2), "客端成员表恢复 [1,2]")
		check(game.world != null and is_instance_valid(game.world), "世界与进度仍有效")
	print("REJOIN_DONE ", failures)
	await create_timer(0.4).timeout
	quit(1 if failures > 0 else 0)
