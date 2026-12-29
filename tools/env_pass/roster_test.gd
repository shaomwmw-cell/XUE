extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://scenes/menu.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_game(0)
	var player = game.player
	player.input_enabled = false
	var failed := 0
	for entry in CharacterRoster.ENTRIES:
		player.set_character(entry.id)
		await process_frame
		var actor = player.self_actor
		if actor == null:
			print("FAIL ",entry.id)
			failed += 1
			continue
		actor.set_flight(true,0.16)
		if actor.look.tuck <= 0.0 and not actor._floating: failed += 1
		actor.set_flight(false,0.05)
		if actor.impact <= 0 or player.fingers.size() != 5: failed += 1
		actor.set_motion(true, 0.91)
		actor.set_pose(-0.6, false, Vector2.UP, 0.1)
		await process_frame
		if actor.mode == "static" or not actor.look.hidden or player.proc_body.visible:
			failed += 1
	game.back_to_menu(false)
	game.queue_free()
	await create_timer(0.25).timeout
	print("ROSTER_DONE ",failed)
	quit(failed)
