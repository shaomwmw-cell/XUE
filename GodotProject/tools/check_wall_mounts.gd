extends SceneTree

# 检查「门诊布局示意图」与「文明行医」横幅是否完整贴在实墙上：
# 1) 不嵌进墙体  2) 离墙面 < 0.18m  3) 水平投影全部落在 row9 的实墙格内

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
const WALL_FACE := 3.20  # row9 墙格朝门诊大厅一侧的表面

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
		print("MOUNT_FAIL WORLD_NOT_FOUND")
		quit(2)
		return
	var bad := 0
	var total := 0
	for name_ in ["map_board", "cloth_banner"]:
		var g: Node = _find_named(root, name_)
		if g == null:
			print("MOUNT_FAIL MISSING ", name_)
			bad += 1
			continue
		var meshes := _meshes(g)
		var xmin := 999.0
		var xmax := -999.0
		var znear := -999.0
		for mi in meshes:
			var a: AABB = mi.global_transform * mi.mesh.get_aabb()
			total += 1
			xmin = minf(xmin, a.position.x)
			xmax = maxf(xmax, a.position.x + a.size.x)
			znear = maxf(znear, a.position.z + a.size.z)
			var err := ""
			if a.position.z + a.size.z > WALL_FACE + 0.002:
				err = "EMBEDDED_IN_WALL"
			elif WALL_FACE - (a.position.z + a.size.z) > 0.18:
				err = "TOO_FAR_FROM_WALL"
			elif not _on_solid_wall(a.position.x + 0.002) or not _on_solid_wall(a.position.x + a.size.x - 0.002):
				err = "OVER_DOORWAY"
			if err != "":
				bad += 1
				print("MOUNT_BAD ", name_, " ", err, " pos=", _v(a.position), " size=", _v(a.size))
		print("MOUNT_INFO ", name_, " meshes=", meshes.size(),
			" x=[", snappedf(xmin, 0.01), ",", snappedf(xmax, 0.01), "]",
			" wall_gap=", snappedf(WALL_FACE - znear, 0.01))
	print("MOUNT_SUMMARY meshes=", total, " bad=", bad)
	quit(0)

func _on_solid_wall(x: float) -> bool:
	var c := int(floor(x / CELL + float(COLS) / 2.0))
	if c < 0 or c >= COLS:
		return false
	return GRID[9][c] == "#"

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var f := _find_world(c)
		if f != null:
			return f
	return null

func _find_named(n: Node, s: String) -> Node:
	if n.name == s:
		return n
	for c in n.get_children():
		var f := _find_named(c, s)
		if f != null:
			return f
	return null

func _meshes(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D and n.mesh != null:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out

func _v(v: Vector3) -> String:
	return "(" + str(snappedf(v.x, 0.01)) + "," + str(snappedf(v.y, 0.01)) + "," + str(snappedf(v.z, 0.01)) + ")"
