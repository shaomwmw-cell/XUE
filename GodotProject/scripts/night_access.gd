extends RefCounted

# 只在原来连通的门洞里装门。两扇值班室入口共用同一把钥匙。
const B=preload("res://scripts/builder.gd")
const P=preload("res://scripts/pbr.gd")
const KEYS={
	"west_key":["挂号处","01",Vector3(-2.27,0.96,-0.056),"门诊大厅的导诊台","开大厅西北角的挂号处门。药房钥匙放在挂号窗口的旧簿旁。"],
	"rx_key":["药房","02",Vector3(-21.60,1.065,-21.966),"挂号窗口右手边","从挂号处往南穿过候诊区，在纸人旁找到药房正门。值班室钥匙在配药桌上。"],
	"duty_key":["值班室","03",Vector3(-21.68,0.815,10.66),"药房的配药桌","回门诊大厅，走东侧收费处、处置室。两扇值班室门都能开。进去找保安门禁卡。"]
}
const GATES=[
	["west",7,4,"west_key","挂号处"],
	["rx",3,9,"rx_key","药房"],
	["duty",17,9,"duty_key","值班室"],
	["duty_east",18,9,"duty_key","值班室东门"]]
const OPEN_SECONDS:=0.69
var gates:Array[Dictionary]=[]
var brass:=B.m("night_brass",Color("d8a052"),0.33,0.61,null,Color("ec9534"),0.34)
var paint:=B.m("gate_jade",Color("45645a"),0.58,0.14)
var plate:=B.m("gate_plate",Color("18352f"),0.46,0.14)
var nickel:=B.m("gate_satin",Color("959c94"),0.38,0.48)
var dark:=B.m("gate_seal",Color("131f1f"))
var ivory:=B.m("door_leaf",Color("bcbb9f"),0.64)
var cover:=B.m("door_cover",Color("344744"),0.39,0.21)
var lens:=B.m("door_lens",Color("88aeab"),0.51,0.05,null,Color("718e89"),0.12)

func group(parent:Node3D,p:Vector3)->Node3D:
	var node:=Node3D.new()
	parent.add_child(node)
	node.position=p
	return node

func build(room:Node3D,rounds,doors:Dictionary)->void:
	for id in KEYS:
		var spec:Array=KEYS[id]
		var key:=group(room,spec[2])
		key.name="route_"+id
		key.rotation.y=0.21 if id=="west_key" else -0.14
		# 黄铜钥匙、钢圈、红色搪瓷号牌；所有图形落在实际台面上。
		var tag:=B.m("enamel_tag",Color("a03524"),0.35,0.24,null,Color("ce4023"),0.2)
		B.box(key,Vector3(0.19,0.009,0.088),Vector3(-0.036,0.005,0.023),tag)
		var label:=B.label3d(key,spec[1]+"  "+spec[0],Vector3(-0.04,0.011,0.023),0,0.026)
		label.rotation.x=-PI/2
		B.torus(key,0.036,0.003,Vector3(0.076,0.012,0.002),nickel)
		B.torus(key,0.024,0.006,Vector3(0.056,0.01,-0.041),brass)
		B.tube(key,0.006,Vector3(0.032,0.009,-0.041),Vector3(-0.102,0.009,-0.041),brass,14)
		for i in 4:
			B.box(key,Vector3(0.008,0.011,0.019+0.009*(i%2)),Vector3(-0.096+i*0.014,0.009,-0.053),brass)
		var glint:=B.light(key,Vector3(0,0.19,0),Color("ffbd67"),0.085,0.62)
		glint.light_specular=0.18
		rounds.register(id,key,"拿取"+spec[0]+"钥匙",spec[1]+"  /  "+spec[0]+"钥匙","铜环上挂着一枚磨旧的红色号牌。\n\n"+spec[4],"key")
	for spec in GATES:
		var p:=Vector3((spec[1]-10.5)*3.2,0,(spec[2]-7.5)*3.2)
		var data:Array=KEYS[spec[3]]
		var entry:={"id":spec[0],"cell":Vector2i(spec[1],spec[2]),"axis":"h","name":spec[4],"need":spec[3],
			"locked":"需要 "+data[1]+" 号"+data[0]+"钥匙。\n\n去"+data[3]+"找一枚红色号牌。","clear":false,
			"pos":p+Vector3(0,1.09,0),"open":false,"opening":false,"elapsed":0.0,"leaves":[],"bulbs":[]}
		var g:=group(room,p)
		g.name="struct_gate_"+spec[0]
		# 两侧套袋实墙和中间滑动门分开登记，开门后侧边仍不可通行。
		for side in [-1,1]:
			var pocket:=group(g,Vector3(1.129*side,0,0))
			pocket.set_meta("footprint",AABB(Vector3(-0.379,0,-0.154),Vector3(0.758,2.2,0.308)))
			for z in [-0.116,0.116]:
				B.box(pocket,Vector3(0.752,2.20,0.068),Vector3(0,1.10,z),paint)
				B.box(pocket,Vector3(0.64,1.91,0.016),Vector3(0,1.129,z*1.33),plate)
				B.box(pocket,Vector3(0.59,1.86,0.013),Vector3(0,1.129,z*1.44),paint)
				B.box(pocket,Vector3(0.74,0.11,0.022),Vector3(0,0.066,z*1.38),nickel)
			var panel:=group(g,Vector3(side*0.375,0,0))
			entry.leaves.append(panel)
			leaf(panel,side)
		for side in [-1,1]:
			var front:=group(g,Vector3(0,0,side*0.165))
			front.rotation.y=0 if side>0 else PI
			B.box(front,Vector3(1.68,0.29,0.033),Vector3(0,2.504,0.018),plate)
			B.label3d(front,spec[4]+"    /    "+data[1],Vector3(0,2.509,0.038),0,0.13)
			B.box(front,Vector3(0.365,0.221,0.024),Vector3(1.12,1.47,0.024),plate)
			B.label3d(front,"夜班  "+data[1],Vector3(1.12,1.47,0.039),0,0.068)
			var bulb:=StandardMaterial3D.new()
			bulb.emission_enabled=true
			bulb.emission_energy_multiplier=1.55
			entry.bulbs.append(bulb)
			B.box(front,Vector3(0.175,0.026,0.025),Vector3(1.12,1.312,0.024),bulb)
			B.box(front,Vector3(1.46,0.068,0.089),Vector3(0,2.202,0),cover)
			B.box(front,Vector3(0.87,0.014,0.06),Vector3(0,2.164,0.031),lens)
			var lamp:=B.light(front,Vector3(0,2.058,0.39),Color("e8d8ad"),0.224,2.57)
			lamp.light_specular=0.18
		doors[spec[0]]=entry
		gates.append(entry)
	reset()

func leaf(g:Node3D,side:int)->void:
	B.box(g,Vector3(0.745,1.195,0.075),Vector3(0,0.604,0),paint)
	B.box(g,Vector3(0.745,0.255,0.075),Vector3(0,2.065,0),ivory)
	for s in [-1,1]:
		B.box(g,Vector3(0.13,0.747,0.075),Vector3(0.307*s,1.57,0),ivory)
	B.box(g,Vector3(0.485,0.75,0.033),Vector3(0,1.57,0),lens)
	B.box(g,Vector3(0.014,2.193,0.082),Vector3(-0.368*side,1.1,0),dark)
	for y in [1.21,1.94]:B.box(g,Vector3(0.532,0.034,0.084),Vector3(0,y,0),cover)
	for s in [-1,1]:
		B.box(g,Vector3(0.036,0.74,0.084),Vector3(s*0.247,1.57,0),cover)
		B.box(g,Vector3(0.715,0.191,0.009),Vector3(0,0.129,0.042*s),nickel)
		B.box(g,Vector3(0.12,0.36,0.009),Vector3(-side*0.25,0.938,s*0.043),plate)
		B.cyl(g,0.025,0.011,Vector3(-side*0.25,0.817,s*0.054),brass,18,Vector3(PI/2,0,0))
		B.box(g,Vector3(0.006,0.026,0.004),Vector3(-side*0.25,0.817,s*0.06),dark)
		B.cyl(g,0.013,0.188,Vector3(-side*0.25,0.987,s*0.068),nickel,12)
		for y in [0.902,1.072]:
			B.tube(g,0.012,Vector3(-side*0.25,y,s*0.042),Vector3(-side*0.25,y,s*0.068),nickel,12)

func pose(d:Dictionary,t:float)->void:
	var travel:=0.75*smoothstep(0.08,1.0,t)
	d.leaves[0].position.x=-0.375-travel
	d.leaves[1].position.x=0.375+travel
	for light in d.bulbs:
		var c:=Color("76c69b") if t>0.0 else Color("e05c3d")
		light.emission=c
		light.albedo_color=c

var on_opened:Callable=Callable()

func tick(dt:float)->void:
	for d in gates:
		if not d.opening:continue
		d.elapsed=minf(d.elapsed+dt,OPEN_SECONDS)
		pose(d,d.elapsed/OPEN_SECONDS)
		if d.elapsed>=OPEN_SECONDS:
			d.opening=false
			d.open=true
			# 1.15：门完全开启时回报章节（触发该门的旁白/异常等后续进度事件）。
			if on_opened.is_valid():on_opened.call(str(d.get("id","")))

func reset()->void:
	for d in gates:
		d.elapsed=0.0
		d.opening=false
		d.open=false
		pose(d,0.0)


