extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok: failures += 1

func run() -> void:
	var game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for chapter in 2:
		game.start_game(chapter)
		game.player.input_enabled = false
		var w = game.world
		for item in w.equipment.units.values():
			var pos: Vector3 = item.pos + item.node.basis.z * 1.05
			pos.y = 0
			var aim: Vector3 = (item.pos - pos - Vector3.UP * 1.66).normalized()
			var prompt: String = w.get_prompt(pos,aim)
			check(not w.is_blocked(pos.x,pos.z) and prompt == item.hint, str(chapter," ",item.id," ",pos," ",item.hint," / ",prompt))
		var shift = game.shift
		for i in [0,1]:
			var item = w.equipment.units["unit_%d" % i]
			var p: Vector3 = item.pos + item.node.basis.z * 1.05
			p.y = 0
			game.player.position = p
			shift.interact({"type":"item","ref":item})
		check(w.flags.has("circuit"),"单人接通双路")
		shift.console.open(true)
		shift.console._channel(1)
		shift.console.close()
		var safe = w.equipment.units.unit_3
		game.player.position = safe.pos + safe.node.basis.z * 1.05
		game.player.position.y = 0
		shift.interact({"type":"item","ref":safe})
		for digit in "000": shift.console._press(digit)
		check(not w.flags.has("archive_open"),"错误密码")
		for digit in w.equipment.CODES[chapter]: shift.console._press(digit)
		check(w.flags.has("archive_open") and shift.shield == 1,"密码开锁与护身符")
		shift.interact({"type":"item","ref":safe})
		check(w.equipment.inside(game.player.position),"进入密档室")
		game.player.position = w.equipment.VAULT
		var drawer = w._focus(game.player.position,Vector3(0,-0.42,-1).normalized(),1.66)
		check(drawer.get("ref",{}).get("id") == "file_drawer","抽屉交互")
		shift.interact(drawer)
		check(w.flags.has("secret_file"),"收集底片")
		game.player.position.z = 1.4
		shift.interact(w._focus(game.player.position,Vector3.BACK,1.66))
		check(not w.equipment.inside(game.player.position),"返回主楼")
		var locker = w.equipment.units.unit_4
		game.player.position = locker.pos + locker.node.basis.z * 1.05
		game.player.position.y = 0
		shift.interact({"type":"item","ref":locker})
		check(shift.blocked() and shift.cover.visible,"更衣柜藏身")
		shift._exit_cover()
		check(not shift.blocked() and game.player.input_enabled,"离开更衣柜")
		for bed in w.equipment.beds.values():
			var p: Vector3 = bed.pos + Vector3(0,0,1.1)
			p.y = 0
			var aim: Vector3 = (bed.pos - p - Vector3.UP * 1.66).normalized()
			check(not w.is_blocked(p.x,p.z),"床尾站位 " + bed.id)
			game.player.position = p
			shift.interact(w._focus(p,aim,1.66))
			check(shift.blocked() and game.player.camera.position.y < 0.3,"床底躲藏 " + bed.id)
			shift._exit_cover()
		var saved: Dictionary = game._world_snapshot()
		game.start_game(chapter,Callable(),saved)
		check(shift.shield == 1 and w.flags.has("secret_file") and w.equipment.vault.visible,"存档恢复机关和护身符")
		var hunter = shift.hunter
		for i in 60: hunter.build_map()
		hunter.grace = 0
		hunter.tick(0.1,shift)
		check(hunter.actor != null and hunter.actor.visible,"鬼怪出场")
		game.player.position = w.spawn_pos
		var origin: Vector3 = hunter.actor.position
		for i in 12: hunter.advance(0.06,1.4)
		check(origin.distance_to(hunter.actor.position) > 0.14,"沿可行路径巡逻")
		shift.status["1"] = "unit_4"
		check(hunter.detect(shift) == 0,"忽略躲藏玩家")
		shift.status.clear()
		hunter.actor.position = w.spawn_pos + Vector3(0.7,0,0)
		game.player.set_flash(true)
		check(hunter.detect(shift) == 1,"近身感知")
		hunter.think(shift)
		check(shift.shield == 0 and not shift.blocked(),"护身符免伤")
		var ev: Array = []
		for i in 4:
			ev = shift.director.choose(shift)
			check(ev.size() == 11, "抽取异象（含 eid/t0/ttl）")
			if ev.size() == 11: shift.director.play(ev,shift)
		# 1.33：96 项种子池按阶段洗牌，不保证前 4 次抽到替身；
		# 显式补一次 double 事件验证替身分支（旧裸类型名仍兼容）。
		if not is_instance_valid(shift.director.double) and ev.size() == 11:
			var dv: Array = ev.duplicate()
			dv[1] = "double"
			dv[8] = 100000 + Time.get_ticks_msec()
			dv[9] = Time.get_ticks_msec()
			dv[10] = 12000
			shift.director.play(dv,shift)
		shift.director.tick(0.1,shift)
		check(is_instance_valid(shift.director.double),"替身激活")
		shift.catch_player(1)
		check(shift.finished and shift.cover.visible,"全员倒地结算")
	game.back_to_menu(false)
	game.queue_free()
	await create_timer(0.25).timeout
	print("SHIFT_DONE ", failures)
	quit(failures)
