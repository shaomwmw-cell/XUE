extends SceneTree

# 验证实体家具碰撞登记是否生效

func _initialize() -> void:
	call_deferred("_run")

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var found := _find_world(c)
		if found != null:
			return found
	return null

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var w := _find_world(root)
	var boxes: Array = w.get("solid_boxes")
	print("SOLID_BOXES=", boxes.size())
	var tests := [
		["导诊台中心", -0.96, -0.65, true],
		["候诊椅", -2.24, 0.32, true],
		["挂号柜台", -22.4, -22.1, true],
		["出生点", 3.2, 1.6, false],
		["大厅空地", 0.0, -4.0, false],
		["排队柱(细杆不挡)", -1.2, -2.0, false]
	]
	for t in tests:
		var got: bool = w.call("is_blocked", float(t[1]), float(t[2]))
		print("BLOCK_TEST ", t[0], " got=", got, " expect=", t[3], " ", "OK" if got == bool(t[3]) else "MISMATCH")
	quit(0)
