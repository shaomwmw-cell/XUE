extends SceneTree

# 第一章布局审计：遍历实际构建出的全部网格世界 AABB，
# 检查穿墙、悬空、交互物无支撑/错位。headless 运行。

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

var entries: Array = []
var wall_boxes: Array = []
var wall_cells: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _wx(c: float) -> float:
	return (c - float(COLS) / 2.0 + 0.5) * CELL

func _wz(r: float) -> float:
	return (r - float(ROWS) / 2.0 + 0.5) * CELL

func _run() -> void:
	for r in ROWS:
		for c in COLS:
			if GRID[r][c] == "#":
				var b := AABB(Vector3(_wx(float(c)) - CELL / 2.0, 0.0, _wz(float(r)) - CELL / 2.0),
					Vector3(CELL, 3.5, CELL))
				wall_boxes.append(b)
				wall_cells.append(Vector2i(c, r))

	var scene: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("start_game", 0)
	await process_frame
	var world: Node = _find_world(root)
	if world == null:
		print("AUDIT_FAIL: WORLD_NOT_FOUND")
		quit(2)
		return

	_collect(world, "")
	print("AUDIT_MESH_COUNT=", entries.size())

	var wall_hits: Array = []
	var floating: Array = []
	for e in entries:
		var a: AABB = e["aabb"]
		# 建筑结构件（门洞过梁、窗洞、墙裙、分区地面）与墙体有意结合，豁免穿墙判定
		if e["path"].contains("/struct_"):
			continue
		# 跳过墙体自身与贴墙装饰条（厚度 <= 0.08m）
		if a.size.y > 3.45 or a.size.x < 0.09 or a.size.z < 0.09:
			continue
		var hits: Array = []
		for i in wall_boxes.size():
			var inter: AABB = a.intersection(wall_boxes[i])
			if inter.size.x > 0.08 and inter.size.y > 0.08 and inter.size.z > 0.08:
				hits.append(wall_cells[i])
		if not hits.is_empty():
			wall_hits.append({"entry": e, "cells": hits})
		if _is_floating(a, e):
			floating.append(e)

	print("=== WALL_INTERSECTIONS (", wall_hits.size(), ") ===")
	for h in wall_hits:
		var e: Dictionary = h["entry"]
		var a: AABB = e["aabb"]
		var cs: String = ""
		for c in h["cells"]:
			cs += "(" + str(c.x) + "," + str(c.y) + ") "
		print("WALL ", e["path"], " pos=", _v(a.position), " size=", _v(a.size), " cells=", cs.strip_edges())

	print("=== FLOATING_SUSPECTS (", floating.size(), ") ===")
	for e in floating:
		var a: AABB = e["aabb"]
		print("FLOAT ", e["path"], " pos=", _v(a.position), " size=", _v(a.size), " bottomY=", snappedf(a.position.y, 0.001))

	# 道具互穿检测：不同道具组内的大体积实体重叠（排除贴墙薄片与建筑结构件）
	var overlaps: Array = []
	for i in entries.size():
		var ea: Dictionary = entries[i]
		var a: AABB = ea["aabb"]
		if str(ea["path"]).contains("/struct_") or a.size.y > 2.8 or a.size.x > 2.8 or a.size.z > 2.8:
			continue
		if minf(a.size.x, minf(a.size.y, a.size.z)) < 0.08:
			continue
		if a.size.x * a.size.y * a.size.z < 0.006:
			continue
		for j in range(i + 1, entries.size()):
			var eb: Dictionary = entries[j]
			if _group(str(ea["path"])) == _group(str(eb["path"])):
				continue
			var b: AABB = eb["aabb"]
			if str(eb["path"]).contains("/struct_") or b.size.y > 2.8 or b.size.x > 2.8 or b.size.z > 2.8:
				continue
			if minf(b.size.x, minf(b.size.y, b.size.z)) < 0.08:
				continue
			if b.size.x * b.size.y * b.size.z < 0.006:
				continue
			var inter: AABB = a.intersection(b)
			if inter.size.x > 0.07 and inter.size.y > 0.07 and inter.size.z > 0.07 \
				and inter.size.x * inter.size.y * inter.size.z > 0.004:
				overlaps.append([ea["path"], eb["path"], inter.size, a, b])
	print("=== PROP_OVERLAPS (", overlaps.size(), ") ===")
	for o in overlaps.slice(0, 40):
		print("OVERLAP ", o[0], " aabb=", _v(o[3].position), _v(o[3].size),
			" <> ", o[1], " aabb=", _v(o[4].position), _v(o[4].size), " vol=", _v(o[2]))

	var items: Array = world.get("interactables")
	print("=== INTERACTABLES (", items.size(), ") ===")
	var bad_items: Array = []
	for it in items:
		var p: Vector3 = it["pos"]
		var support: String = _find_support(p)
		if support == "NONE":
			bad_items.append(it)
			print("BAD_ITEM ", it["id"], " pos=", _v(p), " hint=", it["hint"])
		else:
			print("OK_ITEM ", it["id"], " pos=", _v(p), " support=", support)

	print("AUDIT_SUMMARY walls=", wall_hits.size(), " floating=", floating.size(), " bad_items=", bad_items.size())
	quit(0)

func _find_world(n: Node) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with("chapter1_world.gd"):
		return n
	for c in n.get_children():
		var found := _find_world(c)
		if found != null:
			return found
	return null

func _collect(n: Node, prefix: String) -> void:
	var path: String = prefix + "/" + n.name if prefix != "" else n.name
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var a: AABB = mi.global_transform * mi.mesh.get_aabb()
			# 地面/天花板整块大平面不参与穿墙判定
			if a.size.x < 40.0 and a.size.z < 40.0 and a.size.y < 20.0:
				entries.append({"aabb": a, "path": path})
	for c in n.get_children():
		_collect(c, path)

func _near_wall(a: AABB) -> bool:
	# 水平投影与任一墙格水平距离 < 0.18m 视为壁挂/贴墙
	var margin := 0.18
	for wb in wall_boxes:
		if a.position.y + a.size.y < 0.0 or a.position.y > 3.5:
			continue
		if a.position.x < wb.position.x + wb.size.x + margin and a.position.x + a.size.x > wb.position.x - margin \
			and a.position.z < wb.position.z + wb.size.z + margin and a.position.z + a.size.z > wb.position.z - margin:
			return true
	return false

func _is_floating(a: AABB, e: Dictionary) -> bool:
	if a.position.y <= 0.03:
		return false
	# 吊顶/天花挂件、壁挂件、帘子不按落地物检查
	if a.position.y > 2.35:
		return false
	if _near_wall(a):
		return false
	if a.size.x * a.size.z < 0.02 or a.size.y < 0.09 or a.size.x < 0.10 or a.size.z < 0.10:
		return false
	# 同一组合体（如床架+床垫、角色躯干+下摆）内的构件按整体判定，不单独报悬空
	var sib: String = _group(str(e["path"]))
	for other in entries:
		if other["path"] == e["path"]:
			continue
		if _group(str(other["path"])) == sib:
			var sb: AABB = other["aabb"]
			if sb.position.y < a.position.y + a.size.y - 0.02 and sb.position.y + sb.size.y > a.position.y + 0.02:
				return false
	# 找下方支撑面（顶面与底面接近且水平重叠）
	for other in entries:
		if other["path"] == e["path"]:
			continue
		var b: AABB = other["aabb"]
		var top: float = b.position.y + b.size.y
		if absf(top - a.position.y) > 0.06:
			continue
		var ox: float = minf(a.position.x + a.size.x, b.position.x + b.size.x) - maxf(a.position.x, b.position.x)
		var oz: float = minf(a.position.z + a.size.z, b.position.z + b.size.z) - maxf(a.position.z, b.position.z)
		if ox > 0.04 and oz > 0.04:
			return false
	return true

func _find_support(p: Vector3) -> String:
	# 贴墙
	for i in wall_boxes.size():
		var b: AABB = wall_boxes[i]
		if p.y >= b.position.y - 0.1 and p.y <= b.position.y + b.size.y + 0.1 \
			and p.x >= b.position.x - 0.16 and p.x <= b.position.x + b.size.x + 0.16 \
			and p.z >= b.position.z - 0.16 and p.z <= b.position.z + b.size.z + 0.16:
			return "WALL"
	var best_dist: float = 999.0
	var best: String = "NONE"
	for e in entries:
		var b: AABB = e["aabb"]
		var top: float = b.position.y + b.size.y
		if absf(top - p.y) > 0.09:
			continue
		var dx: float = maxf(b.position.x - p.x, p.x - (b.position.x + b.size.x))
		var dz: float = maxf(b.position.z - p.z, p.z - (b.position.z + b.size.z))
		var d: float = Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length()
		if d < best_dist:
			best_dist = d
			best = e["path"] + " top=" + str(snappedf(top, 0.01)) + " d=" + str(snappedf(d, 0.01))
	if best_dist < 0.18:
		return best
	return "NONE"

func _group(p: String) -> String:
	var parts := p.split("/")
	if parts.size() >= 3:
		return parts[0] + "/" + parts[1] + "/" + parts[2]
	return p

func _v(v: Vector3) -> String:
	return "(" + str(snappedf(v.x, 0.01)) + "," + str(snappedf(v.y, 0.01)) + "," + str(snappedf(v.z, 0.01)) + ")"
