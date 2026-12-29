extends SceneTree

# 加入家具碰撞后的可达性回归：从出生点 BFS，确认 10 个交互物仍可接近

const STEP := 0.4
const X0 := -34.0
const Z0 := -24.0
const NX := 170
const NZ := 125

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
	var solid: Array = w.get("solid_boxes")
	print("SOLID_BOXES=", solid.size())
	# 门后任务点（如担架病历卡）需门禁卡开启，这里模拟通关后全门打开，
	# 单独验证"家具碰撞"本身没有堵死任何必需路径。
	for d in w.get("doors").values():
		d["open"] = true
	var free := []
	for i in NX:
		var col := []
		for j in NZ:
			var x := X0 + float(i) * STEP
			var z := Z0 + float(j) * STEP
			col.append(not w.call("is_blocked", x, z))
		free.append(col)
	var seen := {}
	var q: Array[Vector2i] = []
	var si := int(round((3.2 - X0) / STEP))
	var sj := int(round((1.6 - Z0) / STEP))
	q.append(Vector2i(si, sj))
	seen[Vector2i(si, sj)] = true
	var head := 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var n: Vector2i = cur + d
			if n.x < 1 or n.y < 1 or n.x >= NX - 1 or n.y >= NZ - 1 or seen.has(n):
				continue
			# 近似玩家半径：中心与四邻格都可通行
			if not (free[n.x][n.y] and free[n.x+1][n.y] and free[n.x-1][n.y] and free[n.x][n.y+1] and free[n.x][n.y-1]):
				continue
			seen[n] = true
			q.append(n)
	print("REACHABLE_CELLS=", seen.size())
	var zmin := 999.0
	var zmax := -999.0
	for key: Vector2i in seen:
		var zz := Z0 + float(key.y) * STEP
		zmin = minf(zmin, zz); zmax = maxf(zmax, zz)
	print("REACH_Z_RANGE=", zmin, " .. ", zmax)
	# 目标区域附近的可通行格统计
	var nearfree := 0
	var nearseen := 0
	for i in range(int((3.2 - 3.0 - X0) / STEP), int((3.2 + 3.0 - X0) / STEP)):
		for j in range(int((20.8 - 3.0 - Z0) / STEP), int((20.8 + 3.0 - Z0) / STEP)):
			if i > 0 and j > 0 and i < NX and j < NZ:
				if free[i][j]: nearfree += 1
				if seen.has(Vector2i(i, j)): nearseen += 1
	print("STRETCHER_AREA free=", nearfree, " seen=", nearseen)
	# 竖直通道 c=10 (x=-1.6) 在 row13 (z=17.6) 附近
	for zz in [14.0, 16.0, 17.6, 19.2, 20.8]:
		var ii := int(round((-1.6 - X0) / STEP))
		var jj := int(round((zz - Z0) / STEP))
		print("CHANNEL z=", zz, " free=", free[ii][jj], " seen=", seen.has(Vector2i(ii, jj)))
	var items: Array = w.get("interactables")
	var bad := 0
	for it in items:
		var p: Vector3 = it["pos"]
		var best := 999.0
		for key: Vector2i in seen:
			var x := X0 + float(key.x) * STEP
			var z := Z0 + float(key.y) * STEP
			var d := Vector2(x - p.x, z - p.z).length()
			if d < best:
				best = d
		var ok: bool = best < 2.4
		if not ok:
			bad += 1
		print("REACH ", it["id"], " nearest=", snappedf(best, 0.01), " ", "OK" if ok else "UNREACHABLE")
	print("REACH_SUMMARY bad=", bad)
	quit(0)
