extends SceneTree

# 视觉穿模诊断：列出细长竖直件、红色件、倾斜大薄板、出生点附近高处件
const SPAWN := Vector3(3.2, 0.0, 1.6)
var items: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _collect(n: Node, path: String) -> void:
	if n is MeshInstance3D and n.mesh != null:
		var a: AABB = n.global_transform * n.mesh.get_aabb()
		var mat: Material = n.material_override
		if mat == null and n.mesh.get_surface_count() > 0:
			mat = n.mesh.surface_get_material(0)
		var col := Color(-1, -1, -1)
		if mat is StandardMaterial3D:
			col = mat.albedo_color
		items.append({"p": path, "a": a, "c": col, "rot": n.global_transform.basis.get_euler()})
	for c in n.get_children():
		_collect(c, path + "/" + c.name)

func _fmt(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	_collect(root, "")
	print("CLIP_TOTAL=", items.size())
	for it in items:
		var a: AABB = it["a"]
		var s: Vector3 = a.size
		var c: Color = it["c"]
		var p: String = it["p"]
		var thin: bool = min(s.x, s.z) < 0.07
		var tall: bool = s.y > 0.60
		var red: bool = c.r > 0.45 and c.g < 0.30 and c.b < 0.30
		var near: bool = abs(a.get_center().x - SPAWN.x) < 7.0 and abs(a.get_center().z - SPAWN.z) < 7.0
		var high: bool = a.position.y > 1.9
		var bigflat: bool = max(max(s.x, s.y), s.z) > 1.0 and min(min(s.x, s.y), s.z) < 0.09
		var tag := ""
		if thin and tall: tag += "THIN_TALL "
		if red: tag += "RED "
		if bigflat: tag += "BIG_FLAT "
		if near and high: tag += "NEAR_HIGH "
		if p.to_lower().contains("rope") or p.to_lower().contains("lantern") or p.to_lower().contains("string") or p.to_lower().contains("torus"): tag += "NAME_HIT "
		if tag != "":
			print("CLIP_ITEM ", tag, "| pos=", _fmt(a.position), " size=", _fmt(s),
				" col=(%.2f,%.2f,%.2f)" % [c.r, c.g, c.b], " rot=", _fmt(it["rot"]), " | ", p)
		print("ALL_ITEM | pos=", _fmt(a.position), " size=", _fmt(s),
			" col=(%.2f,%.2f,%.2f)" % [c.r, c.g, c.b], " | ", p)
	quit(0)
