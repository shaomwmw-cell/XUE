extends SceneTree
# 测试会经过正常自动存档流程，请用独立 XDG_DATA_HOME 运行。

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func run() -> void:
	var game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for chapter in 2:
		game.start_game(chapter)
		game.player.input_enabled = false
		var w = game.world
		# 先尝试提前结案，然后按正确顺序完成，住院楼允许先去污洗间。
		var order := [2,0,1,2] if chapter == 0 else [2,1,0,2]
		for i in order.size():
			var idx: int = order[i]
			var item = w.calls.stations[idx]
			var pos: Vector3 = item.pos + item.node.basis.z * 1.25
			pos.y = 0
			var aim: Vector3 = (item.pos - pos - Vector3.UP * 1.66).normalized()
			check(not w.is_blocked(pos.x, pos.z) and w.get_prompt(pos, aim) == item.hint, "站位与提示 " + item.hint)
			check(not w.is_blocked(item.pos.x, item.node.position.z + item.node.basis.z.z * 3.0), "鬼影站位")
			w.interact(pos, aim)
			check(w.flags.has(item.id) == (i != 0), "调查顺序 " + item.id)
			if i == 1:
				var state = w.export_state()
				w.reset_game()
				w.import_state(state)
				check(w.flags.has(item.id) and item.hint.begins_with("已登记"), "恢复调查进度")
		check(game.journal_entries.size() == 1, "解锁档案")
		game._press_station(2, w.flags)
		check(game.journal_entries.size() == 1, "不重复发放")
		if chapter == 1:
			w.flags["ward_key"] = true
			game.player.position = Vector3.ZERO
			await process_frame
			await process_frame
			check(game.played_scares.has("double"), "住院楼走廊替身")
			var doubles := 0
			for prop in w.horror.props:
				if prop is CharacterActor and prop.char_id == game.player.char_id: doubles += 1
			check(doubles == 1, "替身外观与去重")
	game.back_to_menu(false)
	game.queue_free()
	await process_frame
	await process_frame
	print("NIGHT_CALLS_DONE ", failures)
	quit(1 if failures > 0 else 0)
