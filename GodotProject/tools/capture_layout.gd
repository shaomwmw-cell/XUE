extends SceneTree

# 真实窗口渲染一帧并保存，用于视觉复核（非 headless 模式运行）

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var player: Node = _find_player(root)
	if player == null:
		quit(2)
		return
	player.set("input_enabled", false)
	player.set_process(false)
	var cam: Camera3D = player.get_node("Camera3D")
	# 位置、yaw、pitch、输出路径
	var shots := [
		[Vector3(-22.4, 0.0, -18.2), 0.0, -0.14, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_registration.png"],
		[Vector3(25.6, 0.0, 12.2), 0.0, -0.12, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_guard.png"],
		[Vector3(1.6, 0.0, 0.0), 0.45, -0.04, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_lobby.png"],
		[Vector3(1.6, 0.0, 1.6), PI, -0.05, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_corridor.png"],
		[Vector3(-25.6, 0.0, -4.2), 0.0, -0.10, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_waiting.png"],
		[Vector3(1.6, 0.0, 23.4), 0.0, -0.10, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_emergency.png"],
		[Vector3(1.6, 0.0, 1.6), 0.0, 0.22, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_lantern.png"],
		[Vector3(-25.6, 0.0, 6.0), 0.0, -0.12, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_dolls.png"],
		[Vector3(7.0, 0.0, -2.0), -1.57, -0.02, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_mirror.png"],
		[Vector3(-24.0, 0.0, 1.6), PI, -0.03, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_pharmacy.png"],
		[Vector3(-1.6, 0.0, 0.0), 0.0, -0.02, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_hallwall.png"],
		[Vector3(3.2, 0.0, 1.6), 0.0, -0.05, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_spawn.png"],
		[Vector3(0.0, 0.0, 1.0), 0.0, -0.04, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_chairs.png"],
		[Vector3(0.0, 0.0, -4.0), PI, 0.02, "D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_map.png"]
	]
	for s in shots:
		player.set("global_position", s[0])
		player.set("yaw", float(s[1]))
		cam.rotation = Vector3(float(s[2]), float(s[1]), 0.0)
		await process_frame
		await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png(str(s[3]))
		print("CAPTURE_SAVED=", str(s[3]))
	# 惊吓体近景复核
	var world := _find_world(root)
	var ent: Node3D = world.get("scare_entity")
	if ent != null:
		ent.visible = true
		ent.position = Vector3(1.6, 0.0, -5.0)
		player.set("global_position", Vector3(1.6, 0.0, 0.4))
		cam.rotation = Vector3(-0.05, 0.0, 0.0)
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_scare.png")
		print("CAPTURE_SAVED=scar")
		ent.visible = false
	# 病历档案弹窗复核
	scene.call("_on_doc", "挂号簿 · 1993-07-14", "凌晨三点，挂号窗口的灯还亮着。\n\n最后一页被撕去，纸缝里只剩下用红墨水反复描过的名字：周明远。\n\n登记时间栏写着：03:00，值班护士：无。")
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("D:/Users/Shx/Desktop/快捷/AI-game/tools/layout_preview_doc.png")
	print("CAPTURE_SAVED=doc")
	quit(0)

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var found := _find_world(c)
		if found != null:
			return found
	return null

func _find_player(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("player.gd"):
		return n
	for c in n.get_children():
		var found := _find_player(c)
		if found != null:
			return found
	return null
