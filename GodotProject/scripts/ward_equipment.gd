extends RefCounted

const B = preload("res://scripts/builder.gd")
# 沿墙布置，朝向为走廊或房间内侧。按地图分别选择分路、监控和藏身位置。
const PLANS := [
	[
		["west", -22.0,-9.48,0], ["east", 23.0,-9.48,0],
		["screen", -6.4,-9.48,0], ["safe", 6.4,-9.48,0],
		["locker", -12.0,-9.48,0], ["locker", 11.5,-9.48,0],
		["locker", -26.0,3.06,PI], ["locker", 26.0,3.06,PI],
		["locker", -12.5,6.55,0], ["locker", 21.0,6.55,0]
	],
	[
		["west",-12.5,-4.94,PI], ["east",16.0,4.94,0],
		["screen",-5.8,4.94,0], ["safe",5.8,-4.94,PI],
		["locker",-17.0,-1.46,0], ["locker",-5.0,1.46,PI],
		["locker",8.5,-1.46,0], ["locker",19.5,1.46,PI],
		["locker",-11.0,-4.94,PI], ["locker",21.0,-4.94,PI]
	]
]
const TITLES := {"west":"合闸 · 西路", "east":"合闸 · 东路", "screen":"查看监控", "safe":"开启保险柜","locker":"躲进更衣柜"}
# 1.32 P2：默认码保留作兼容，开局由房主种子通过 set_code 改写当前章节的答案。
var CODES := ["731","406"]
var case_code := ""
var units := {}
var beds := {}
var chapter := 0
var wall := B.m("locker_enamel",Color("365753"),0.6,0.24)
var edge := B.m("locker_edge",Color("75857a"),0.43,0.46)
var recess := B.m("locker_inner",Color("111c1e"),0.9)
var paper := B.m("file_cover",Color("c2ab82"),0.85)

func set_code(code: String) -> void:
	if code.length() != 3 or not code.is_valid_int(): return
	case_code = code
	CODES[chapter] = code

func build(world, mode: int) -> void:
	chapter = mode
	build_vault(world)
	var spots := [Vector3(world._wx(19.2),0,world._wz(7.6)),Vector3(world._wx(19.7),0,world._wz(11.0))]
	if mode == 1:
		spots.clear()
		for x in [-23.4,-20.2,-17.0,-3.4,1.4,16.8]: spots.append(Vector3(x,0,-12.5))
	for bed in spots:
		var key := "bed_hide_%d" % beds.size()
		var item := {"id":key,"unit":"bed","kind":"unit","node":null,"pos":bed + Vector3(0,0.41,1.09),
			"hint":"躲到床底","taken":false,"requires":"","once":false}
		beds[key] = item
		world.interactables.append(item)
	for spec in PLANS[mode]:
		var kind: String = spec[0]
		var node := Node3D.new()
		node.name = "WardUnit%d" % units.size()
		world.add_child(node)
		node.rotation.y = spec[3]
		var normal := node.basis.z
		var depth := 0.54 if kind == "locker" else 0.24
		var height := 1.97 if kind == "locker" else 0.79
		var y := height/2 if kind == "locker" else 1.38
		var origin := Vector3(spec[1],0,spec[2])
		for dx in [0.0,0.9,-0.9,1.8,-1.8,2.7,-2.7,3.6,-3.6]:
			node.position = origin + Vector3.RIGHT * dx
			if _fits(world,node.position,normal,depth): break
		var id := "unit_%d" % units.size()
		var point := node.position + normal * (depth + 0.04) + Vector3.UP * 1.35
		var item := {"id":id,"kind":"unit","unit":kind,"node":node,"pos":point,
			"taken":false,"requires":"","once":false,"hint":TITLES[kind]}
		world.interactables.append(item)
		units[id] = item
		var center := node.position + normal * depth/2 + Vector3.UP*y
		var size := Vector3(0.78,height,depth)
		var box := AABB(center - size / 2,size)
		world.occluders.append(box)
		for x in [box.position.x,box.end.x]:
			for z in [box.position.z,box.end.z]:
				var cell = world.cell_of(x,z)
				if not world.cell_solids.has(cell): world.cell_solids[cell] = []
				if not world.cell_solids[cell].has(box): world.cell_solids[cell].append(box)
		B.box(node,size,Vector3(0,y,depth/2),wall)
		var face := Node3D.new()
		node.add_child(face)
		face.position = Vector3(0,y,depth)
		B.box(face,Vector3(0.72,height-0.06,0.025),Vector3.ZERO,recess)
		if kind == "locker":
			B.box(face,Vector3(0.695,1.88,0.025),Vector3(0,0,0.019),edge)
			for j in 5:
				B.box(face,Vector3(0.44,0.021,0.02),Vector3(0,0.77-j*0.05,0.038),recess)
			B.box(face,Vector3(0.06,0.25,0.075),Vector3(0.215,0.05,0.04),recess)
			B.label3d(face,"更衣  %02d" % units.size(),Vector3(0,0.39,0.041),0,0.079)
		elif kind == "safe":
			for j in 4:
				B.box(face,Vector3(0.42,0.04,0.08),Vector3(0,-0.27+j*0.05,0.04),paper)
			var pivot := Node3D.new()
			face.add_child(pivot)
			pivot.position = Vector3(-0.34,0,0.09)
			item.hinge = pivot
			B.box(pivot,Vector3(0.68,0.68,0.052),Vector3(0.34,0,0),edge)
			B.cyl(pivot,0.12,0.054,Vector3(0.39,0,0.05),recess,18,Vector3(PI/2,0,0))
			B.label3d(pivot,"封 存",Vector3(0.34,0.23,0.031),0,0.082)
		else:
			B.label3d(face,TITLES[kind],Vector3(0,0.24,0.026),0,0.074)
			item.lamp = B.cyl(face,0.036,0.027,Vector3(-0.26,-0.27,0.03),edge,12,Vector3(PI/2,0,0))
			if kind == "screen":
				B.box(face,Vector3(0.56,0.34,0.04),Vector3.ZERO,edge)
				B.label3d(face,"CH  03",Vector3(0,0,0.027),0,0.074)
			else:
				for j in 3:
					B.box(face,Vector3(0.115,0.255,0.03),Vector3((j-1)*0.155,0,0.03),paper)
				item.lever = B.box(face,Vector3(0.48,0.055,0.08),Vector3(0,-0.08,0.09),edge)

func _fits(world, p: Vector3, normal: Vector3, depth: float) -> bool:
	for offset in [0.0,-0.38,0.38]:
		for forward in [0.08,depth,depth+0.58,depth+1.05]:
			var at: Vector3 = p + Vector3.RIGHT * offset + normal * forward
			if world.is_blocked(at.x,at.z): return false
	var back := p - normal * 0.4
	if not world.is_blocked(back.x,back.z): return false
	for other in world.interactables:
		if other.pos.distance_to(p + Vector3.UP * 1.35) < 1.25: return false
	return true

func refresh(flags: Dictionary, active: String = "") -> void:
	if vault != null:
		vault.visible = flags.has("archive_open")
		if not drawer.has_meta("opening"): drawer.position.z = 0.38 if flags.has("secret_file") else 0.0
	for item in units.values():
		var k: String = item.unit
		if item.has("lamp"):
			var on := flags.has("circuit") or active == k
			var color := Color("6ae9ca") if on else Color("ef533e")
			item.lamp.material_override = B.m("unit_light",color,0.35,0.0,null,color,1.7)
			if item.has("lever"): item.lever.position.y = 0.08 if on else -0.08
		if k == "safe":
			item.hinge.rotation.y = -1.48 if flags.has("archive_open") else 0.0
			item.hint = "推开背板 · 进入密档室" if flags.has("archive_open") else TITLES[k]


# 保险柜背板下的旧卷宗库单独建在主楼外，通过暗门进出。
const VAULT := Vector3(44,0,0)
var drawer: Node3D
var vault: Node3D

func inside(p: Vector3) -> bool:
	return p.x > 39 and p.x < 49 and absf(p.z) < 4

func vault_blocked(x: float,z: float) -> bool:
	return absf(x-VAULT.x) >= 1.92 or absf(z) >= 2.47 or (absf(x-VAULT.x) < 0.83 and z < -1.64)

func _vault_target(world, id: String, pos: Vector3, text: String) -> void:
	world.interactables.append({"id":id,"unit":id,"kind":"unit","node":null,
		"pos":VAULT + pos,"hint":text,"taken":false,"once":false,"requires":"archive_open"})

func build_vault(world) -> void:
	vault = Node3D.new()
	vault.name = "SealedArchive"
	world.add_child(vault)
	vault.position = VAULT
	for y in [-0.05,3.05]:
		B.box(vault,Vector3(5,0.1,5),Vector3(0,y,0),edge)
	for side in [-1,1]:
		B.box(vault,Vector3(5,3,0.12),Vector3(0,1.5,side*2.55),wall)
		B.box(vault,Vector3(0.12,3,5),Vector3(side*2.46,1.5,0),wall)
		B.box(vault,Vector3(0.45,2.42,4.86),Vector3(side*2.2,1.21,0),recess)
		for i in 5:
			B.box(vault,Vector3(0.56,0.045,4.86),Vector3(side*2.17,0.32+i*0.46,0),edge)
			for j in 6:
				var height := 0.28 + 0.04 * ((j+i)%4)
				B.box(vault,Vector3(0.34,height,0.71),Vector3(side*2.12,0.35+i*0.46+height/2,j*0.79-1.98),paper if (j+i)%3 else wall)
	B.box(vault,Vector3(1.56,1.11,0.76),Vector3(0,0.56,-2.08),recess)
	drawer = Node3D.new()
	vault.add_child(drawer)
	B.box(drawer,Vector3(1.44,0.28,0.64),Vector3(0,0.9,-1.99),edge)
	B.box(drawer,Vector3(0.33,0.045,0.08),Vector3(0,0.89,-1.64),wall)
	B.box(drawer,Vector3(0.46,0.02,0.32),Vector3(0,1.05,-1.93),paper)
	B.label3d(vault,"封 存  ·  1993",Vector3(0,1.86,-2.47),0,0.18)
	B.box(vault,Vector3(1.35,2.33,0.09),Vector3(0,1.16,2.44),recess)
	B.label3d(vault,"出 口",Vector3(0,1.56,2.38),PI,0.17)
	B.light(vault,Vector3(0,2.6,-0.65),Color("ffd9a5"),1.42,5.0)
	_vault_target(world,"file_drawer",Vector3(0,0.94,-1.59),"拉开卷宗抽屉")
	_vault_target(world,"return",Vector3(0,1.42,2.35),"离开密档室")
