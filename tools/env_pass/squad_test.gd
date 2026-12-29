extends SceneTree

# 启动四个独立实例，传入 -- 0 / 1 / 2 / 3。中转模式追加 --net-relay-url=... 和房间号。
var game
var slot: int
var failures := 0
var elapsed := 0.0

func _initialize() -> void:
	call_deferred("run")

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 150:
		print("FAIL timeout ",slot," ",game.member_ids," ",game.profiles," ",game.in_game)
		quit(1)
	return false

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ",name)
	if not ok: failures += 1

func run() -> void:
	var args := OS.get_cmdline_user_args()
	slot = int(args[0])
	var relay := Array(args).any(func(arg): return arg.begins_with("--net-relay-url="))
	game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var net = game.net
	game.nickname.text = "护士%d" % slot
	if slot == 0:
		if relay: net.host_relay()
		else: net.host_direct()
		while not net.active: await process_frame
		print("HOST_READY ",net.room_code)
	else:
		if relay: net.join_relay(args[-1])
		else: net.join_direct("127.0.0.1")
	while game.member_ids.size() < 4 or game.profiles.size() < 4: await process_frame
	check(game.team_stage.cast.size() == 4,"大厅四人模型")
	if slot == 0:
		check(game.lobby_start.disabled,"未准备不能开局")
		while game.lobby_start.disabled: await process_frame
		game.lobby_start.pressed.emit()
	else:
		await create_timer(0.6).timeout
		game.lobby_start.pressed.emit()
	while not game.in_game or game.loading_busy: await process_frame
	var p = game.player
	var w = game.world
	var shift = game.shift
	p.input_enabled = false
	var unit = w.equipment.units["unit_0" if slot == 0 else "unit_1"]
	p.position = unit.pos + unit.node.basis.z * 1.05
	p.position.y = 0
	while game.remote_players.size() < 3: await process_frame
	print("FOUR_READY ",slot)
	if slot == 0:
		for id in game.remote_targets.keys():
			while game.remote_targets[id].p.distance_to(w.equipment.units.unit_1.pos) > 2.8: await process_frame
		await create_timer(0.2).timeout
		shift.interact({"type":"item","ref":unit})
		check(shift.first == "west","房主西路合闸")
		shift.breaker(1,"east")
		check(not w.flags.has("circuit"),"单人不能代替队友合闸")
	elif slot == 1:
		while shift.first != "west": await process_frame
		shift.interact({"type":"item","ref":unit})
	while not w.flags.has("circuit"): await process_frame
	check(shift.first.is_empty(),"双路合闸同步")
	p.position = w.spawn_pos
	if slot != 0: p.position.x += 1.0
	if slot == 0:
		await create_timer(1).timeout
		shift.catch_player(1)
	else:
		while not shift.status.has("1"): await process_frame
		check(not shift.blocked(),"队友倒地")
		if slot == 1:
			await create_timer(0.5).timeout
			shift.request("assist","1")
	while shift.status.has("1"): await process_frame
	check(not shift.finished and not shift.blocked(),"救援成功")
	if slot == 0:
		shift.hunter.grace = 0.0
		shift.hunter.think_time = 3
	while not is_instance_valid(shift.hunter.actor): await process_frame
	check(shift.hunter.actor.visible,"鬼怪同步")
	if "--soak" in args:
		var start := Time.get_ticks_msec()
		var speed := 0.6 + 0.1 * slot
		while Time.get_ticks_msec() - start < 60000:
			var t := float(Time.get_ticks_msec() - start) * 0.001
			p.yaw = sin(t * speed)
			p.pitch = cos(t * speed) * 0.7
			p.crouching = sin(t) > 0.4
			p.set_flash(cos(t) > 0.0)
			if slot == 0: shift.hunter.think_time = 3.0
			await process_frame
		check(game.remote_players.size() == 3 and net.active,"四人持续在线 60 秒")
	await create_timer(2.0 if slot == 0 else 1.25).timeout
	print("SQUAD_DONE ",failures)
	game.back_to_menu(false)
	game.queue_free()
	await create_timer(0.15).timeout
	quit(failures)
