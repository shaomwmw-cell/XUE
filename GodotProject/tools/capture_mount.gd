extends SceneTree

# 复核门诊布局示意图与布质横幅贴墙后的正视图 / 斜侧视图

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
		[Vector3(3.2, 0, 1.6), PI, 0.06, "mount_spawn"],
		[Vector3(3.2, 0, -0.6), PI, 0.10, "mount_far"],
		[Vector3(1.0, 0, 0.2), PI - 0.22, 0.08, "mount_left"],
		[Vector3(6.0, 0, 0.2), PI + 0.22, 0.08, "mount_right"],
		[Vector3(3.2, 0, -1.2), PI, 0.30, "mount_up"],
		[Vector3(3.2, 0, 2.2), PI, 0.02, "mount_close"]
	]
	for s in shots:
		player.set("global_position", s[0])
		player.set("yaw", float(s[1]))
		cam.rotation = Vector3(float(s[2]), float(s[1]), 0.0)
		await process_frame
		await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png("D:/Users/Shx/Desktop/快捷/AI-game/tools/mount_" + str(s[3]) + ".png")
		print("MOUNT_SHOT=", str(s[3]))
	quit(0)
