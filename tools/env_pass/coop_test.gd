extends SceneTree
# 同时运行两个进程，用户参数分别为 host / join。中转模式追加 --net-relay-url=ws://... 和房间号。
var game
var failures := 0
var host := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func run() -> void:
	var args := OS.get_cmdline_user_args()
	host = args.has("host")
	var relay := Array(args).any(func(arg): return arg.begins_with("--net-relay-url="))
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var net = game.net
	if host:
		if relay: net.host_relay()
		else: net.host_direct()
		while not net.active: await process_frame
		print("HOST_READY ", net.room_code)
		while (net._relay_ids.size() < 2 if relay else net.get_multiplayer().get_peers().is_empty()):
			await process_frame
		await create_timer(0.35).timeout
		net.start_game()
	else:
		if relay: net.join_relay(args[-1])
		else: net.join_direct("127.0.0.1")
	while not game.in_game or game.loading_busy: await process_frame
	var player = game.player
	player.input_enabled = false
	player.set_character("m_skeleton" if host else "vu_skeleton")
	player.yaw = 0.82
	player.pitch = -0.55
	player.crouching = true
	player.set_flash(true)
	while game.remote_actors.is_empty() or game.remote_actors.values()[0].char_id == "default": await process_frame
	var moved := false
	for step in 20:
		player.position.x += 0.12
		await create_timer(0.08).timeout
		var peer = game.remote_actors.values()[0]
		moved = moved or peer._blend > 0.45
	var actor = game.remote_actors.values()[0]
	var avatar = actor.get_parent()
	check(actor.char_id == ("vu_skeleton" if host else "m_skeleton"), "对端皮肤")
	check(moved, "步态切换")
	check(absf(avatar.rotation.y - 0.82) < 0.03 and absf(actor.look.pitch + 0.55) < 0.03, "水平/俯仰跟随")
	check(actor.scale.y < 0.8 and avatar.get_node("Torch").visible and avatar.get_node("Torch").rotation.x < -0.5, "蹲姿及手电")
	if not host:
		game._on_scare("双端惊吓", Vector3(1,0,-2))
		game._on_scare("双端惊吓", Vector3(1,0,-2))
	var deadline := Time.get_ticks_msec() + 4500
	while not game.world.scare_entity.visible and Time.get_ticks_msec() < deadline: await process_frame
	check(game.world.scare_entity.position.is_equal_approx(Vector3(1,0,-2)) and game.world.scare_timer > 0, "共享鬼影位置")
	check(game.last_face_ms > 0 and game.face_index == 0, "贴脸只播一次")
	if not host:
		var box = game.world.calls.stations[0]
		var pos := Vector3(box.pos.x,0,box.pos.z + 1.25)
		net.send_interact(pos, (box.pos - pos - Vector3.UP * 1.66).normalized(), 1.66)
	await create_timer(1.0).timeout
	check(game.world.flags.has("night_call_0") and game.world.horror.watchers.size() == 1, "调查进度与远处人影")
	check(actor._blend < 0.05, "停步")
	var rejoin_limit := Time.get_ticks_msec() + 14000
	if host:
		while not game.remote_players.is_empty() and Time.get_ticks_msec() < rejoin_limit: await process_frame
		while game.remote_players.is_empty() and Time.get_ticks_msec() < rejoin_limit: await process_frame
		check(game.remote_players.size() == 1,"重新接入")
	else:
		await create_timer(0.4).timeout
		game.back_to_menu(false)
		await create_timer(0.7).timeout
		game._open_multiplayer()
		check(not game.room_start.disabled,"重新加入上局入口")
		game.room_start.pressed.emit()
		while (not game.in_game or game.loading_busy) and Time.get_ticks_msec() < rejoin_limit: await process_frame
		check(game.in_game and game.world.flags.has("night_call_0"),"重新加入并恢复进度")
	print("COOP_DONE ", failures)
	await create_timer(1.5 if host else 0.9).timeout
	game.back_to_menu(false)
	game.queue_free()
	await create_timer(0.15).timeout
	quit(1 if failures > 0 else 0)
