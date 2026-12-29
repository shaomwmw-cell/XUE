extends RefCounted
# 两条可选夜班任务。进度直接使用章节 flags，跟随现有存档和中途加入快照。
const B = preload("res://scripts/builder.gd")
const ROUTES := [
	[
		["门诊大厅", Vector3(-4.6, 1.38, -9.49), 0.0, "取号"],
		["候诊区", Vector3(-23.4, 1.38, -9.49), 0.0, "叫号"],
		["处置室", Vector3(21.4, 1.38, -9.49), 0.0, "销号"]
	],
	[
		["301 病房", Vector3(-14.4, 1.38, -4.91), PI, "复位床铃"],
		["污洗间", Vector3(18.2, 1.38, 4.91), 0.0, "复位床铃"],
		["护士站", Vector3(-4.2, 1.38, 4.91), 0.0, "接通总机"]
	]
]
const STORIES := [
	["遗失的号票", "叫号器吐出一张温热的票。\n\n患者：周明远　　挂号时间：03:00\n处置结果：死亡　销号人：周明远\n\n票根背面印着一枚沾满墨水的指纹，纹路和你的一模一样。"],
	["无人接听", "总机里传来两声铃响。\n\n「护士，301 的床单送到了。可是……人还在里面。」\n\n你翻开送洗单。经手人那一栏，签的是你的名字。"]
]
var chapter: int
var stations: Array[Dictionary] = []
var on_press: Callable

func build(room: Node3D, items: Array, mode: int) -> void:
	chapter = mode
	for i in 3:
		var spec: Array = ROUTES[chapter][i]
		var box := Node3D.new()
		box.name = "CallStation%d" % i
		room.add_child(box)
		box.position = spec[1]
		box.rotation.y = spec[2]
		var steel := B.m("call_case", Color("60665e"), 0.6, 0.3)
		var dark := B.m("call_inset", Color("151d1a"))
		B.box(box, Vector3(0.48,0.60,0.12), Vector3.ZERO, steel)
		B.box(box, Vector3(0.436,0.55,0.02), Vector3(0,0,0.066), dark)
		B.label3d(box, spec[3], Vector3(0,0.161,0.081), 0, 0.068)
		for slot in 4:
			B.box(box, Vector3(0.29,0.009,0.015), Vector3(0,0.082-slot*0.024,0.082), steel)
		var lamp := B.cyl(box,0.063,0.045,Vector3(0,-0.139,0.092),steel,20,Vector3(PI/2,0,0))
		var item := {"id":"night_call_%d" % i, "call_index":i, "kind":"call", "hint":"",
			"node":box, "pos":box.position + box.basis.z * 0.12, "lamp":lamp,
			"taken":false, "requires":"", "once":false}
		items.append(item)
		stations.append(item)

func refresh(flags: Dictionary) -> void:
	for item in stations:
		var done := flags.has(item.id)
		var color := Color("4de6bb") if done else Color("e54832")
		item.lamp.material_override = B.m("call_lamp",color,0.35,0.0,null,color,1.8)
		var spec: Array = ROUTES[chapter][item.call_index]
		item.hint = ("已登记" if done else spec[3]) + "  ·  " + spec[0]

func press(index: int, flags: Dictionary) -> void:
	if on_press.is_valid(): on_press.call(index, flags)

func next_step(flags: Dictionary) -> String:
	var missing := PackedStringArray()
	for i in 2:
		if not flags.has(stations[i].id):
			missing.append(ROUTES[chapter][i][0])
			if chapter == 0: break
	if not missing.is_empty():
		if chapter == 1: return "床铃未复位  ·  " + "、".join(missing)
		return "遗失的号票  ·  去" + missing[0] + ("取号" if missing[0] == "门诊大厅" else "叫号")
	return "请去处置室销号" if chapter == 0 else "两声铃响重叠了，回护士站接通总机"

func can_press(index: int, flags: Dictionary) -> bool:
	if flags.has(stations[index].id): return false
	if index == 2: return flags.has(stations[0].id) and flags.has(stations[1].id)
	return chapter == 1 or index == 0 or flags.has(stations[0].id)
