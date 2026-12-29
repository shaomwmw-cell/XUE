extends SceneTree

# 视觉异常诊断：列出所有带旋转、穿地/穿顶、以及大体量红/绿材质的网格

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var world: Node = _find_world(root)
	if world == null:
		print("DIAG_FAIL")
		quit(2)
		return
	var out: Array = []
	_collect(world, "", out)
	print("DIAG_TOTAL=", out.size())
	var n_rot := 0
	var n_vert := 0
	var n_col := 0
	for e in out:
		var mi: MeshInstance3D = e["mi"]
		var a: AABB = e["aabb"]
		var rot: Vector3 = mi.global_rotation
		var mat := mi.material_override as StandardMaterial3D
		var col := Color(0, 0, 0)
		var has_tex := false
		if mat != null:
			col = mat.albedo_color
			has_tex = mat.albedo_texture != null
		var rot_big := absf(rot.x) > 0.05 or absf(rot.y) > 0.05 or absf(rot.z) > 0.05
		var bad_vert := a.position.y < -0.03 or (a.position.y + a.size.y) > 3.56
		var reddish := col.r > col.g * 1.25 and col.r > col.b * 1.4 and col.r > 0.25
		var greenish := col.g > col.r * 1.2 and col.g > 0.20
		var big := a.size.length() > 0.55
		if rot_big:
			n_rot += 1
			if n_rot <= 60:
				print("ROT ", _p(mi), " rot=", _v(rot), " pos=", _v(a.position), " size=", _v(a.size), " col=", _c(col), " tex=", has_tex)
		if bad_vert:
			n_vert += 1
			if n_vert <= 40:
				print("VERT ", _p(mi), " pos=", _v(a.position), " size=", _v(a.size), " col=", _c(col))
		if (reddish or greenish) and big and has_tex == false:
			n_col += 1
			if n_col <= 50:
				print("COLOR ", _p(mi), " pos=", _v(a.position), " size=", _v(a.size), " col=", _c(col), " rot=", _v(rot))
		# 布幔类：带纹理的薄竖板 / 大角度旋转的非结构件
		var is_struct := str(_p(mi)).contains("/struct_")
		if has_tex and a.size.x < 0.12 and a.size.y > 1.0 and not is_struct:
			print("CLOTH ", _p(mi), " pos=", _v(a.position), " size=", _v(a.size), " rot=", _v(rot))
		if rot_big and not is_struct and absf(rot.y) < 3.0 and absf(rot.x) < 3.0 and absf(rot.z) < 3.0:
			print("TILT ", _p(mi), " pos=", _v(a.position), " size=", _v(a.size), " rot=", _v(rot), " col=", _c(col))
	print("DIAG_ROT=", n_rot, " DIAG_BAD_VERT=", n_vert, " DIAG_COLOR=", n_col)
	quit(0)

func _collect(n: Node, path: String, out: Array) -> void:
	if n is MeshInstance3D and n.mesh != null:
		var mi := n as MeshInstance3D
		var a: AABB = mi.global_transform * mi.mesh.get_aabb()
		out.append({"mi": mi, "aabb": a, "path": path + "/" + mi.name})
	for c in n.get_children():
		_collect(c, path + "/" + n.name, out)

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var f := _find_world(c)
		if f != null:
			return f
	return null

func _p(n: Node) -> String:
	return n.get_path()

func _v(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

func _c(c: Color) -> String:
	return "(%.2f,%.2f,%.2f)" % [c.r, c.g, c.b]
