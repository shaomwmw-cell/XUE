extends SceneTree

# 精确复现用户截图的邻域机位（导诊台/候诊椅/排队柱交界），自动匹配亮度特征

const USER_IMG := "C:/Users/Shx/.workbuddy/clipboard-images/clipboard-2026-12-24T10-14-30-893Z-49c08c41.jpg"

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

func _region(img: Image, x0: float, x1: float, y0: float, y1: float) -> float:
	var w := img.get_width(); var h := img.get_height()
	var sum := 0.0; var n := 0
	for y in range(int(y0 * h), int(y1 * h), 6):
		for x in range(int(x0 * w), int(x1 * w), 6):
			var c := img.get_pixel(x, y)
			sum += (c.r + c.g + c.b) / 3.0
			n += 1
	return sum / maxf(1.0, float(n))

func _feat(img: Image) -> Vector3:
	return Vector3(_region(img, 0.36, 0.64, 0.15, 0.90),
		_region(img, 0.04, 0.30, 0.15, 0.90),
		_region(img, 0.70, 0.96, 0.15, 0.90))

func _run() -> void:
	var ui := Image.load_from_file(USER_IMG)
	var uf := Vector3.ZERO
	if ui != null:
		uf = _feat(ui)
		print("USER_FEAT=", uf)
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
		[Vector3(-1.0,0,-0.5), 1.5708, -1.15],
		[Vector3(-1.0,0,-0.5), 1.40, -1.15],
		[Vector3(-1.0,0,-0.5), 1.75, -1.15],
		[Vector3(-1.0,0,-0.5), 1.5708, -1.30],
		[Vector3(-1.0,0,-0.5), 1.5708, -1.00],
		[Vector3(-1.4,0,-0.5), 1.5708, -1.15],
		[Vector3(-0.6,0,-0.5), 1.5708, -1.15],
		[Vector3(-1.0,0,-0.2), 1.5708, -1.15],
		[Vector3(-1.0,0,-0.8), 1.5708, -1.15],
		[Vector3(-1.0,0,-0.5), 1.45, -1.25],
		[Vector3(-1.4,0,-0.2), 1.45, -1.15],
		[Vector3(-0.6,0,-0.8), 1.70, -1.15]
	]
	var results := []
	var idx := 0
	for s in shots:
		idx += 1
		var tag := "k%02d" % idx
		player.set("global_position", s[0])
		player.set("yaw", float(s[1]))
		cam.rotation = Vector3(float(s[2]), float(s[1]), 0.0)
		await process_frame
		await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png("D:/Users/Shx/Desktop/快捷/AI-game/tools/clip_shot_" + tag + ".png")
		var f := _feat(img)
		var d := (f - uf).length()
		results.append([d, tag, s[0], s[1], s[2]])
		print("SHOT ", tag, " pos=", s[0], " yaw=", s[1], " pitch=", s[2], " feat=", f, " dist=", d)
	results.sort_custom(func(a, b): return a[0] < b[0])
	print("=== BEST MATCHES ===")
	for r in results.slice(0, 6):
		print("BEST ", r[1], " dist=", r[0], " pos=", r[2], " yaw=", r[3], " pitch=", r[4])
	quit(0)
