extends SceneTree

# 全场壁挂件贴墙审计：找出水平投影跨在通道门洞（非墙格）上的挂件。
# 判定：网格贴近某个 '#' 墙格的某一侧面，沿墙方向的两端必须都落在实墙格内。

const CELL := 3.2
const COLS := 22
const ROWS := 16
const GRID := [
	"######################",
	"#.......#....#.......#",
	"#.......#....#.......#",
	"#.......#....#.......#",
	"#####.#.##..##.##.####",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"###.#####..######..###",
	"#......#......#......#",
	"#......#......#......#",
	"#......#......#......#",
	"##########.###########",
	"#....................#",
	"######################"
]

func _initialize() -> void:
	call_deferred("_run")

func _wx(c: float) -> float:
	return (c - float(COLS) / 2.0 + 0.5) * CELL

func _wz(r: float) -> float:
	return (r - float(ROWS) / 2.0 + 0.5) * CELL

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / CELL + float(COLS) / 2.0)), int(floor(z / CELL + float(ROWS) / 2.0)))

func _is_wall(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return false
	return GRID[r][c] == "#"

func _run() -> void:
	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var world: Node = _find_world(root)
	if world == null:
		print("ALLMOUNT_FAIL WORLD_NOT_FOUND")
		quit(2)
		return
	var entries := _collect(world)
	print("ALLMOUNT_MESHES=", entries.size())
	var bad_count := 0
	var mount_count := 0
	for e in entries:
		var a: AABB = e["aabb"]
		var path: String = e["path"]
		if path.contains("/struct_"):
			continue
		# 只看离地较高的薄挂件（墙裙/扶手/落地家具不在此列）
		if a.position.y < 0.55 or a.size.y > 2.8:
			continue
		if a.size.x > 6.0 or a.size.z > 6.0:
			continue
		var best: Dictionary = {}
		var best_d := 0.20
		for r in ROWS:
			for c in COLS:
				if GRID[r][c] != "#":
					continue
				var wx := _wx(float(c)); var wz := _wz(float(r))
				var x0 := wx - CELL / 2.0; var x1 := wx + CELL / 2.0
				var z0 := wz - CELL / 2.0; var z1 := wz + CELL / 2.0
				var dx := maxf(maxf(x0 - (a.position.x + a.size.x), a.position.x - x1), 0.0)
				var dz := maxf(maxf(z0 - (a.position.z + a.size.z), a.position.z - z1), 0.0)
				var d := maxf(dx, dz)
				if d < best_d:
					best_d = d
					best = {"c": c, "r": r, "wx": wx, "wz": wz, "dx": dx, "dz": dz}
		if best.is_empty():
			continue
		mount_count += 1
		print("ALLMOUNT_ITEM ", _v(a.position), " ", _v(a.size), " | ", path)
		# 用「挂件与墙格在沿墙方向上的重叠长度」判断贴哪一面：
		# 贴 z 面时 x 方向有重叠、z 方向在墙外；贴 x 面时 z 方向有重叠、x 方向在墙外。
		var wx: float = best["wx"]; var wz: float = best["wz"]
		var ov_x: float = minf(a.position.x + a.size.x, wx + CELL / 2.0) - maxf(a.position.x, wx - CELL / 2.0)
		var ov_z: float = minf(a.position.z + a.size.z, wz + CELL / 2.0) - maxf(a.position.z, wz - CELL / 2.0)
		ov_x = maxf(ov_x, 0.0); ov_z = maxf(ov_z, 0.0)
		var along_x: bool = ov_x >= ov_z
		var err := ""
		if along_x:
			var p0 := a.position.x + 0.003
			var p1 := a.position.x + a.size.x - 0.003
			var c0 := _cell(p0, best["wz"])
			var c1 := _cell(p1, best["wz"])
			if not _is_wall(c0.x, best["r"]) or not _is_wall(c1.x, best["r"]):
				err = "OVER_DOORWAY_X c=%d..%d r=%d" % [c0.x, c1.x, best["r"]]
		else:
			var p0 := a.position.z + 0.003
			var p1 := a.position.z + a.size.z - 0.003
			var c0 := _cell(best["wx"], p0)
			var c1 := _cell(best["wx"], p1)
			if not _is_wall(best["c"], c0.y) or not _is_wall(best["c"], c1.y):
				err = "OVER_DOORWAY_Z r=%d..%d c=%d" % [c0.y, c1.y, best["c"]]
		if err != "":
			bad_count += 1
			print("ALLMOUNT_BAD ", err, " pos=", _v(a.position), " size=", _v(a.size),
				" wall=(c", best["c"], ",r", best["r"], ") | ", path)
	print("ALLMOUNT_SUMMARY mounts=", mount_count, " bad=", bad_count)
	quit(0)

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var f := _find_world(c)
		if f != null:
			return f
	return null

func _collect(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D and n.mesh != null:
		var a: AABB = n.global_transform * n.mesh.get_aabb()
		if a.size.x < 40.0 and a.size.z < 40.0 and a.size.y < 20.0:
			out.append({"aabb": a, "path": n.get_path()})
	for c in n.get_children():
		out.append_array(_collect(c))
	return out

func _v(v: Vector3) -> String:
	return "(" + str(snappedf(v.x, 0.01)) + "," + str(snappedf(v.y, 0.01)) + "," + str(snappedf(v.z, 0.01)) + ")"
