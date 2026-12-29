extends SceneTree

# 修复家具碰撞后，玩家被挡在导诊台外的正常俯视/水平视角复核

func _initialize() -> void:
	call_deferred("_run")

func _find_player(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("player.gd"):
		return n
	for c in n.get_children():
		var found := _find_player(c)
		if found != null:
			return found
	return null

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var player: Node = _find_player(root)
	player.set("input_enabled", false)
	player.set_process(false)
	var cam: Camera3D = player.get_node("Camera3D")
	var shots := [
		[Vector3(-0.6,0,0.5), 1.7, -1.15, "fixed_desk_outside"],
		[Vector3(3.2,0,1.6), 0.0, -0.75, "fixed_spawn_down"],
		[Vector3(3.2,0,1.6), 0.0, -0.05, "fixed_spawn_level"]
	]
	for s in shots:
		player.set("global_position", s[0])
		player.set("yaw", float(s[1]))
		cam.rotation = Vector3(float(s[2]), float(s[1]), 0.0)
		await process_frame
		await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png("D:/Users/Shx/Desktop/快捷/AI-game/tools/clip_" + str(s[3]) + ".png")
		print("FIXED_SHOT=", str(s[3]))
	quit(0)
