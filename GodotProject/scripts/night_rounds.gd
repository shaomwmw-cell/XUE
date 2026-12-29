extends RefCounted
# 旧院的夜班交接线。所有坐标以米计，陈设与线索共用承载面的高度。
const B=preload("res://scripts/builder.gd")
const M=preload("res://scripts/models.gd")
const P=preload("res://scripts/pbr.gd")
const A=preload("res://scripts/ward_art.gd")
var drawer:Node3D
var slide:Tween
var root:Node3D
var entries:Array
var wood:Material
var steel:Material
var card:Material
var cap:Material
var tags:Material
var med_drawers:Dictionary={}
var med_step:=0
var med_solved:=false
var med_seq:Array=["med_12","med_03","med_19","med_07"]

func group(p:Vector3,yaw:float=0.0)->Node3D:
	var g:=Node3D.new()
	root.add_child(g)
	g.position=p
	g.rotation.y=yaw
	return g

func register(id:String,carrier:Node3D,hint:String,title:String,body:String,kind:String="doc")->void:
	entries.append({"id":id,"pos":carrier.global_position,"hint":hint,"title":title,"text":body,
		"kind":kind,"requires":"","once":true,"taken":false,"archive":false,
		"node":carrier,"base_y":carrier.global_position.y,"scare_msg":""})

func record(id:String,p:Vector3,yaw:float,hint:String,title:String,body:String,kind:String="doc")->void:
	var g:=group(p,yaw)
	B.box(g,Vector3(0.275,0.016,0.351),Vector3(0,0.008,0),tags)
	B.box(g,Vector3(0.246,0.009,0.318),Vector3(0.004,0.021,0),card)
	B.box(g,Vector3(0.103,0.012,0.026),Vector3(0,0.028,-0.142),steel)
	for i in 6:
		B.box(g,Vector3(0.181-(i%3)*0.023,0.001,0.003),Vector3(-0.008,0.026,-0.05+i*0.019),cap)
	var stamp:=B.label3d(g,"市立二院",Vector3(0,0.028,-0.092),0,0.027,Color("5c2521"))
	stamp.rotation.x=-PI/2
	B.torus(g,0.027,0.002,Vector3(0.058,0.027,0.105),tags)
	if kind=="key":
		var brass:=B.m("worn_brass",Color("d5ae6c"),0.42,0.44)
		B.torus(g,0.023,0.004,Vector3(-0.075,0.031,0.054),brass)
		B.tube(g,0.005,Vector3(-0.053,0.032,0.054),Vector3(0.034,0.032,0.054),brass)
		for x in [0.015,0.028]:
			B.box(g,Vector3(0.008,0.009,0.018),Vector3(x,0.032,0.063),brass)
	register(id,g,hint,title,body,kind)

# 同材质装订夹合为单次绘制，整架使用一个占位体。
func files(pos:Vector3,angle:float,label:String)->void:
	var g:=group(pos,angle)
	g.set_meta("footprint",AABB(Vector3(-0.8,0,-0.21),Vector3(1.6,1.93,0.42)))
	for side in [-1,1]:
		B.box(g,Vector3(0.033,1.93,0.42),Vector3(side*0.781,0.965,0),wood)
	B.box(g,Vector3(1.55,1.93,0.035),Vector3(0,0.965,-0.19),wood)
	var paints:=[card,cap,B.m("buff",Color("a7875d")),B.m("folder",Color("816153"))]
	var index_mat:Material=B.m("index",Color("d9d5bf"))
	var pieces:Dictionary={}
	for i in 6:
		var y:=0.064+0.367*i
		B.box(g,Vector3(1.57,0.028,0.416),Vector3(0,y,0),wood)
		if i==5:break
		for j in 18:
			if (j*7+i*11+int(absf(pos.x)))%13<2:continue
			var h:=0.277+0.043*sin(i*3.4+j*4.29)
			var p:=Vector3(-0.707+j*0.083,y+0.014+h/2,0.025+0.019*sin(j*17.0))
			# 加载优化：直接写合批 SurfaceTool，不再为每本档案创建/销毁临时 MeshInstance。
			var fmat:Material=paints[(i*3+floori(j/4.0))%4]
			if not pieces.has(fmat):pieces[fmat]=SurfaceTool.new()
			pieces[fmat].append_from(B.rounded_mesh(Vector3(0.077,h,0.275)),0,Transform3D(Basis(),p))
			if not pieces.has(index_mat):pieces[index_mat]=SurfaceTool.new()
			pieces[index_mat].append_from(B.rounded_mesh(Vector3(0.052,0.088,0.003)),0,Transform3D(Basis(),p+Vector3(0,h*0.21,0.139)))
	for mat in pieces:
		var mi:=MeshInstance3D.new()
		mi.mesh=pieces[mat].commit()
		mi.material_override=mat
		g.add_child(mi)
	B.box(g,Vector3(0.87,0.129,0.025),Vector3(0,1.877,0.218),cap)
	B.label3d(g,label,Vector3(0,1.877,0.234),0,0.073)

func ledger_case()->void:
	var g:=group(Vector3(28.32,0,15.47),PI)
	g.set_meta("footprint",AABB(Vector3(-0.67,0,-0.34),Vector3(1.34,1.12,0.68)))
	for side in [-1,1]:
		B.box(g,Vector3(0.048,1.11,0.65),Vector3(side*0.637,0.555,0),wood)
	B.box(g,Vector3(1.29,1.04,0.028),Vector3(0,0.54,-0.306),wood)
	B.box(g,Vector3(1.37,0.051,0.68),Vector3(0,1.115,0),wood)
	for i in 4:
		var y:=0.058+0.259*i
		B.box(g,Vector3(1.25,0.028,0.64),Vector3(0,y,0),wood)
		var tray:=Node3D.new()
		g.add_child(tray)
		tray.position.y=y+0.138
		B.box(tray,Vector3(1.198,0.225,0.035),Vector3(0,0,0.313),cap)
		B.box(tray,Vector3(1.18,0.025,0.565),Vector3(0,-0.095,0.007),wood)
		for side in [-1,1]:
			B.box(tray,Vector3(0.025,0.184,0.55),Vector3(side*0.575,0,0.012),wood)
			B.tube(tray,0.012,Vector3(side*0.43,0,0.364),Vector3(side*0.267,0,0.364),steel,12)
			for offset in [0.43,0.267]:
				B.tube(tray,0.011,Vector3(side*offset,0,0.32),Vector3(side*offset,0,0.37),steel)
		B.box(tray,Vector3(0.26,0.095,0.012),Vector3(0,0,0.337),tags if i==3 else card)
		B.label3d(tray,"封 存" if i==3 else "0%d 卷"%(i+1),Vector3(0,0,0.345),0,0.05,Color.WHITE if i==3 else Color("392d25"))
		if i==3:
			drawer=tray
			M.instance("binder",tray,Vector3(0,-0.076,0.052),0.09,0.089,0.432,0.31)
			var point:=Node3D.new()
			tray.add_child(point)
			point.position=Vector3(0,0,0.365)
			register("sealed",point,"检查封存抽屉","封存病案 · 第 307 号","两把钥匙先后转过半圈。病案袋里只有一张黑白合影。\n\n照片上，今晚值班的四个人站在正门外，门内还有一个人，穿着我的衣服。背面写着：\n「拍照的人没有出来。」\n\n【支线完成：第五个夜班】")
	M.instance("medbox",g,Vector3(-0.36,1.141,0),0.17,0.25,0.39,0.26)
	B.wall_board(root,Vector3(28.28,1.96,15.948),1.32,0.72,PI,"封存病案 · 双人交接")

func unlock()->void:
	slide=drawer.create_tween()
	slide.tween_property(drawer,"position:z",0.31,0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func reset()->void:
	if slide and slide.is_valid():slide.kill()
	drawer.position.z=0
	med_reset()

func overhead(p:Vector3)->void:
	# 旧式吊杆工作灯，下缘高于视线，位置由工作面确定。
	for side in [-1,1]:
		var at:=p+Vector3(0.345*side,0,0)
		B.tube(root,0.007,at,Vector3(at.x,3.50,at.z),steel)
	B.task_light(root,p,false)

func build(parent:Node3D,interactables:Array)->void:
	root=parent
	entries=interactables
	wood=P.get_mat("wood",Vector2(2,1),Color("8e7d64"))
	steel=B.m("steel_handle",Color("8c938b"),0.41,0.59)
	card=B.m("case_paper",Color("ddceb2"),0.91)
	cap=B.m("old_paint",Color("395753"),0.74,0.16)
	tags=B.m("archive_red",Color("ae3629"),0.78,0.02,null,Color("d44929"),0.12)
	# 导诊台侧翼、护士工作面和后排病历槽
	M.instance("office_desk",root,Vector3(-2.25,0,-0.13),PI/2,0.96,1.66,0.64)
	M.instance("wood_chair",root,Vector3(-1.32,0,0.31),PI,0.87,0.54,0.53)
	M.instance("binder",root,Vector3(-2.24,0.96,0.28),-0.18,0.06,0.29,0.34)
	M.instance("medbox",root,Vector3(-2.21,0.96,-0.49),0.2,0.211,0.36,0.25)
	B.light(root,Vector3(-1.48,1.27,-0.61),Color("ffc47d"),0.39,2.72)
	record("handover",Vector3(-0.56,0.96,-0.62),0.04,"翻看导诊交接夹","失物交接 · 第五个夜班","值班室有只贴着红签的抽屉，得用两把钥匙一起开。\n一把交给收费处复核员，一把由处置室 01 床的护士保管。\n\n表上有四个人的签名。第五行，墨还没干。")
	# 北门两侧：写字台和寄存柜
	files(Vector3(-5.93,0,-20.1),PI/2,"寄存 · 西")
	M.instance("office_desk",root,Vector3(5.81,0,-20.24),-PI/2,0.84,1.79,0.77)
	M.instance("stool",root,Vector3(4.99,0,-20.52),0,0.47)
	record("visits",Vector3(5.76,0.84,-20.08),-PI/2,"翻看探视登记","正门 · 探视登记","末班车已经开走了。保安用蓝墨水划掉了所有离院时间。\n最后一栏：『请从急诊通道东端接人。』")
	# 挂号病案区与财务对账区
	for x in [-18.56,-16.91,-15.26]:
		files(Vector3(x,0,-21.94),0,"门诊病案  %02d"%int(-x))
	files(Vector3(-15.23,0,-17.58),PI/2,"待归档")
	files(Vector3(-15.23,0,-19.24),PI/2,"补录")
	M.instance("cart",root,Vector3(-16.64,0,-18.17),0.18,0.94,0.91,0.54)
	record("missing",Vector3(-29.7,0.79,-17.14),PI/2,"检查退回的病案","退件单 · 旧楼","第 307 号病历查无此人。送件人的工号和收件人的工号一模一样。\n病案员在页脚画了一个小小的红圈。")
	files(Vector3(29.54,0,-21.93),0,"收据存根")
	files(Vector3(27.88,0,-21.93),0,"住院押金")
	M.instance("drawer_cabinet",root,Vector3(18.22,0,-21.92),0,1.22,1.52,0.55)
	M.instance("binder",root,Vector3(18.59,1.22,-21.88),0.11,0.13,0.42,0.28)
	record("account_key",Vector3(15.94,0.79,-20.89),0,"拿取财务铜钥匙","财务联 · 铜钥匙","复核员把铜钥匙压在收据下。标签：值班室封存抽屉，左锁。\n另一把钥匙在处置室 01 床床头柜。","key")
	# 候诊区分隔成输液等候及登记两条动线
	A.drape(root,Vector3(-28.22,2.52,-5.68),4.2,"z")
	for z in [-3.68,-1.74]:
		M.instance("wood_chair",root,Vector3(-30.83,0,z),PI/2,0.87,0.51,0.57)
		A.stand(root,Vector3(-30.59,0,z+0.48))
	M.instance("nightstand",root,Vector3(-29.44,0,-2.68),PI/2,0.74,0.57,0.46)
	record("number",Vector3(-29.42,0.74,-2.68),PI/2,"查看过号凭条","候诊区 · 叫号记录","02:58　306 号。\n02:59　308 号。\n03:00　307 号。\n\n下一行重复印着：请陪同人员先行离开。")
	# 调剂双面工作岛；收药、分装与复核分开
	for z in [9.37,11.31,13.25]:
		M.instance("office_desk",root,Vector3(-25.8,0,z),PI/2,0.88,1.9,0.88)
		M.instance("medbox",root,Vector3(-25.91,0.88,z-0.54),PI/2,0.24,0.39,0.265)
		for i in 4:A.vial(root,Vector3(-26.02,0.88,z-0.12+i*0.162),i)
		M.instance("binder",root,Vector3(-25.69,0.88,z+0.63),0.07,0.033,0.29,0.38)
	overhead(Vector3(-25.8,2.39,11.27))
	record("vial",Vector3(-25.61,0.88,11.29),PI/2,"核对退药单","药房 · 多出来的一瓶","库房退回一瓶未拆封的生理盐水。\n瓶签写着明天的日期。退药人：周明远。")
	# 组合谜题：配药单只给"药名顺序"，编号写在药屉标签上，须自己对应。
	record("rx_order",Vector3(-22.06,0.822,10.36),0.05,"核对配药单","药房 · 配药单","住院部 307 床，夜间加配一剂：\n　茯苓 → 柴胡 → 甘草 → 半夏\n\n按这个顺序去西墙药柜拉屉；拉错一格，四只药屉会全部推回去。")
	med_cabinet(Vector3(-31.72,0,14.55),PI/2)
	# 处置室保留床间通道，补器械准备台
	record("bed_key",Vector3(19.01,0.69,-7.87),0,"取下 01 床钥匙","留观联 · 床头钥匙","钥匙拴在旧床卡上，齿口沾着蓝墨水。标签：值班室封存抽屉，右锁。\n收费处复核台保管左锁钥匙。","key")
	M.instance("office_desk",root,Vector3(19.28,0,2.56),PI,0.84,2.28,0.75)
	M.instance("medbox",root,Vector3(18.65,0.84,2.56),PI,0.25,0.42,0.29)
	for i in 5:A.vial(root,Vector3(19.11+i*0.18,0.84,2.49),i)
	B.treatment_cart(root,Vector3(17.58,0,1.63),0.16)
	B.wall_board(root,Vector3(19.42,1.83,3.148),1.34,0.72,PI,"换药登记")
	# 值班室：储物区、交接柜与休息隔断
	files(Vector3(14.48,0,6.85),0,"巡楼交接")
	files(Vector3(13.29,0,8.44),PI/2,"巡楼记录")
	A.drape(root,Vector3(27.92,2.54,11.52),3.1,"z")
	ledger_case()
	overhead(Vector3(28.31,2.56,14.86))
	# 电梯厅与急诊通道各有一处沿墙工作面
	M.instance("office_desk",root,Vector3(4.6,0,15.45),PI,0.82,1.96,0.74)
	M.instance("desk_lamp",root,Vector3(5.21,0.82,15.47),PI,0.45,0.38,0.36)
	B.light(root,Vector3(5.18,1.14,15.32),Color("ffc080"),0.31,2.28)
	record("lift_log",Vector3(4.37,0.82,15.42),PI,"核对电梯检修簿","电梯厅 · 维修记录","三楼以上只有一层水箱间，电梯不通。\n凌晨两点五十九分，井道里响起一声到站铃。维修工拔掉了电闸。\n一分钟后，铃又响了。")
	M.instance("drawer_cabinet",root,Vector3(21.52,0,19.62),0,0.93,1.18,0.56)
	record("transfer",Vector3(21.49,0.93,19.64),0,"阅读转运存根","急诊 · 空车","护工只推来一辆空车，刹车没有松过。\n我去签字的时候，秤上多出了一个人的重量。")


	# 分区导向标识悬挂在实际门洞前，方向随观察侧变化。
	wayfinding(Vector3(0,2.59,-8.79), "← 挂号    |    正门 ↑    |    收费 →", "门诊大厅   ·   导诊台")
	wayfinding(Vector3(-3.11,2.62,2.62),"门诊大厅   ·   正门","电梯厅    |    后廊 →")
	wayfinding(Vector3(-23.97,2.55,2.63),"候诊区","药房   ·   取药窗口")
	wayfinding(Vector3(22.31,2.60,2.76),"处置室","值班室")
	# 各工作区以玻璃屏风或台柜相连，不再将单张桌子散落在房间中央。
	partition(Vector3(23.46,0,-3.94),PI/2,2.94,"器 械 准 备")
	partition(Vector3(24.05,0,9.33),PI/2,2.12,"值 班 登 记")
	partition(Vector3(-27.79,0,10.54),PI/2,2.27,"药 品 核 对")
	partition(Vector3(-28.26,0,-18.38),PI/2,2.51,"病 案 登 记")
	M.instance("nightstand",root,Vector3(24.44,0,-4.49),0,0.81,0.55,0.58)
	M.instance("medbox",root,Vector3(24.44,0.81,-4.49),0.04,0.235,0.33,0.25)
	M.instance("drawer_cabinet",root,Vector3(27.23,0,9.57),0,0.84,0.84,0.65)
	M.instance("binder",root,Vector3(27.23,0.84,9.53),0.17,0.13,0.36,0.28)
	M.instance("trash",root,Vector3(26.84,0,10.29),0,0.47,0.31,0.31)
	files(Vector3(31.52,0,8.52),-PI/2,"职工排班")
	files(Vector3(-19.96,0,15.43),PI,"处方存根")
	M.instance("wood_chair",root,Vector3(-22.8,0,9.6),0.16,0.84,0.49,0.51)
	# 原等候区的诊疗边界与叫号点
	M.instance("drawer_cabinet",root,Vector3(-24.51,0,-9.12),0,0.95,1.54,0.58)
	M.instance("binder",root,Vector3(-24.91,0.95,-9.14),0.12,0.09,0.4,0.34)
	M.instance("desk_lamp",root,Vector3(-24.04,0.95,-9.1),0,0.48,0.38,0.38)
	B.light(root,Vector3(-24,1.26,-8.99),Color("f5c183"),0.32,2.67)
	call_bell(Vector3(-24.46,0.95,-8.98))
	# 分流牌下是登记处与缴费窗口的排队带
	for sx in [-22.4,22.4]:
		for dx in [-1.93,1.93]:
			var x:float=sx+dx
			for z in [-18.05,-19.84]:
				if sx<0 and z< -19:continue
				var pin:=group(Vector3(x,0,z))
				pin.set_meta("footprint",AABB(Vector3(-0.1,0,-0.1),Vector3(0.2,0.9,0.2)))
				B.cyl(pin,0.125,0.029,Vector3.UP*0.017,steel,20)
				B.cyl(pin,0.025,0.86,Vector3.UP*0.45,steel,16)
				B.sph(pin,0.048,Vector3.UP*0.86,steel)
			var prev:=Vector3(x+(signf(dx)*0.07 if sx<0 else 0.0),0.82,-19.84)
			for i in range(1,15):
				var t:=i/14.0
				var p:=Vector3(x,0.82-0.242*sin(t*PI),-19.84+1.79*t)
				if sx<0:p.x+=signf(dx)*0.07*(1-t)
				B.tube(root,0.022,prev,p,tags,10)
				prev=p
			var cord:=group(Vector3(x,0,-18.945))
			cord.set_meta("footprint",AABB(Vector3(-0.043,0,-0.9),Vector3(0.086,0.9,1.8)))
	# 地面留痕：整套道具跟随桌面与柜体高度，不遮挡原有交互位。
	for spec in [[-23.9,1.065,-22.12],[22.98,1.065,-21.99],[-1.83,0.96,-0.55],[25.67,0.815,9.38],[4.96,0.82,15.52]]:
		var p:=Vector3(spec[0],spec[1],spec[2])


		cup(p)
	# 封闭的候梯厅照明嵌入顶部门套。
	overhead(Vector3(3.2,3.17,7.64))
	overhead(Vector3(-22.38,2.44,-8.74))
	B.task_light(root,Vector3(4.53,2.26,-9.48),false)
	B.task_light(root,Vector3(-8.0,2.49,-9.48),true)
	B.task_light(root,Vector3(24.72,2.12,-9.48),false)
	# 轮椅临时停靠位靠近分诊台，保留通往北门的中间通道
	M.instance("wheelchair",root,Vector3(4.23,0,-7.68),-0.71,0.95)
	M.instance("nightstand",root,Vector3(5.59,0,-8.94),0,0.76,0.55,0.46)
	M.instance("binder",root,Vector3(5.53,0.76,-8.91),0.13,0.042,0.34,0.26)
	A.stand(root,Vector3(5.31,0,-7.98))
	M.instance("cart",root,Vector3(-9.73,0,-3.05),-0.38,0.93,1.09,0.62)
	# 票据复核台旁：靠墙存放的箱柜及台账
	M.instance("wood_cabinet",root,Vector3(13.27,0,-19.8),PI/2,1.91,1.27,0.6)
	M.instance("wood_cabinet",root,Vector3(13.27,0,-18.44),PI/2,1.91,1.27,0.6)
	M.instance("drawer_cabinet",root,Vector3(29.91,0,-17.56),-PI/2,0.94,1.4,0.58)
	M.instance("binder",root,Vector3(29.93,0.94,-17.48),0.16,0.1,0.29,0.33)

var bell_lamp:OmniLight3D
var bell_face:Label3D
func call_bell(pos:Vector3)->void:
	var g:=group(pos)
	B.cyl(g,0.102,0.036,Vector3.UP*0.018,cap,24)
	B.sph(g,1,Vector3.UP*0.04,steel,Vector3(0.091,0.064,0.091))
	B.cyl(g,0.009,0.035,Vector3.UP*0.118,steel,12)
	B.cyl(g,0.023,0.012,Vector3.UP*0.14,tags,20)
	bell_lamp=B.light(g,Vector3(0,0.23,0),Color("fa5833"),0,1.9)
	bell_face=B.label3d(g,"",Vector3(0,0.49,-0.51),0,0.128,Color("f9ab6e"))
	B.box(g,Vector3(1.08,0.25,0.06),Vector3(0,0.49,-0.555),cap)
	var anchor:=Node3D.new()
	g.add_child(anchor)
	register("call_bell",anchor,"按下候诊台的铃","候诊台 · 叫号","铃响后，停了多年的叫号牌跳到了 307。\n隔帘后有一张过号凭条，像是刚刚印出来的。")
func call_next(active:bool)->void:
	bell_lamp.light_energy=0.42 if active else 0.0
	bell_face.text="请 307 号就诊" if active else "暂停叫号"

func wayfinding(p:Vector3,front:String,back:String)->void:
	var g:=group(p)
	for x in [-1.21,1.21]:
		B.tube(g,0.009,Vector3(x,0.14,0),Vector3(x,3.49-p.y,0),steel)
	B.box(g,Vector3(2.78,0.37,0.098),Vector3.ZERO,cap)
	B.box(g,Vector3(2.75,0.013,0.105),Vector3(0,-0.168,0),B.m("sign_strip",Color("729d92"),0.41,0,null,Color("84b187"),0.63))
	B.label3d(g,front,Vector3(0,0,0.053),0,0.138)
	B.label3d(g,back,Vector3(0,0,-0.053),PI,0.138)
	B.light(g,Vector3(0,-0.233,0),Color("82baac"),0.16,2.65)

# 药房组合谜题：四只药屉（编号 + 药名），按配药单顺序拉开；顺序不对全部推回。
func med_pull(id:String,out:bool)->void:
	var front:Node3D=med_drawers.get(id,null)
	if front==null:return
	var prev:Tween=front.get_meta("med_tw") if front.has_meta("med_tw") else null
	if prev!=null and prev.is_valid():prev.kill()
	var tw:=front.create_tween()
	front.set_meta("med_tw",tw)
	tw.tween_property(front,"position:z",0.21 if out else 0.0,0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func med_reset()->void:
	med_step=0
	med_solved=false
	for id in med_drawers:
		var front:Node3D=med_drawers[id]
		if front==null:continue
		var tw:Tween=front.get_meta("med_tw") if front.has_meta("med_tw") else null
		if tw!=null and tw.is_valid():tw.kill()
		front.position.z=0.0

func med_cabinet(p:Vector3,yaw:float)->void:
	var g:=group(p,yaw)
	g.set_meta("footprint",AABB(Vector3(-0.86,0,-0.26),Vector3(1.72,1.86,0.52)))
	for side in [-1,1]:
		B.box(g,Vector3(0.035,1.86,0.52),Vector3(side*0.8425,0.93,0),wood)
	B.box(g,Vector3(1.72,0.035,0.52),Vector3(0,1.8425,0),wood)
	B.box(g,Vector3(1.72,0.62,0.03),Vector3(0,1.53,-0.245),cap)
	B.box(g,Vector3(1.72,0.2,0.48),Vector3(0,0.1,-0.02),cap)
	B.box(g,Vector3(1.72,0.03,0.5),Vector3(0,0.21,0),wood)
	B.box(g,Vector3(1.72,0.03,0.46),Vector3(0,1.235,0),wood)
	B.box(g,Vector3(0.03,1.0,0.44),Vector3(0,0.72,0),wood)
	B.box(g,Vector3(0.58,0.035,0.46),Vector3(0,0.725,0),wood)
	# 上柜双开门与铭牌
	for side in [-1,1]:
		B.box(g,Vector3(0.78,0.56,0.028),Vector3(side*0.405,1.53,0.232),wood)
		B.sph(g,0.016,Vector3(side*0.06,1.42,0.256),steel)
	B.label3d(g,"中 药 饮 片",Vector3(0,1.71,0.256),0,0.082,Color("e6dcc4"))
	# 四只药屉：上排 03/07，下排 12/19；标签同时写编号与药名
	for spec in [["med_03","03  柴胡",-0.42,0.985],["med_07","07  半夏",0.42,0.985],
			["med_12","12  茯苓",-0.42,0.47],["med_19","19  甘草",0.42,0.47]]:
		var front:=Node3D.new()
		g.add_child(front)
		front.position=Vector3(spec[2],spec[3],0.22)
		B.box(front,Vector3(0.80,0.46,0.038),Vector3.ZERO,wood)
		B.box(front,Vector3(0.56,0.22,0.006),Vector3(0,-0.005,0.021),card)
		B.label3d(front,spec[1],Vector3(0,-0.005,0.026),0,0.105,Color("2b221b"))
		B.tube(front,0.009,Vector3(-0.16,-0.17,0.032),Vector3(0.16,-0.17,0.032),steel,12)
		for sx in [-0.15,0.15]:
			B.tube(front,0.008,Vector3(sx,-0.17,0.032),Vector3(sx,-0.17,0.008),steel,8)
		med_drawers[spec[0]]=front
		var point:=Node3D.new()
		front.add_child(point)
		point.position=Vector3(0,0,0.16)
		register(spec[0],point,"拉开 %s 号药屉" % str(spec[0]).substr(4),"药屉 · "+str(spec[0]).substr(4),"抽屉里铺着一层干药草，底下压着半张旧领药单。")
		entries[entries.size()-1]["once"]=false

func partition(p:Vector3,yaw:float,width:float,name:String)->void:
	var g:=group(p,yaw)
	g.set_meta("footprint",AABB(Vector3(-width/2,0,-0.075),Vector3(width,1.92,0.15)))
	var frosted:=B.m("frosted",Color(0.39,0.57,0.55,0.33),0.67)
	frosted.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	for j in 4:
		var x:=width*(j/3.0-0.5)
		B.box(g,Vector3(0.043,1.94,0.068),Vector3(x,0.97,0),steel)
		B.box(g,Vector3(0.082,0.057,0.157),Vector3(x,0.029,0),steel)
	for j in 3:
		var x:=width*(j-1)/3
		B.box(g,Vector3(width/3-0.035,0.89,0.039),Vector3(x,0.525,0),wood)
		B.box(g,Vector3(width/3-0.035,0.90,0.012),Vector3(x,1.45,0),frosted)
	for h in [0.08,0.98,1.92]:
		B.box(g,Vector3(width,0.043,0.07),Vector3(0,h,0),steel)
	B.box(g,Vector3(0.78,0.177,0.087),Vector3(0,1.55,0),cap)
	for side in [-1,1]:
		B.label3d(g,name,Vector3(0,1.55,0.046*side),0 if side>0 else PI,0.079)

func cup(p:Vector3)->void:
	var g:=group(p)
	B.cyl(g,0.046,0.094,Vector3.UP*0.047,B.m("enamel_cup",Color("d5d7be"),0.36),24)
	B.torus(g,0.045,0.003,Vector3.UP*0.094,cap)
	B.cyl(g,0.042,0.002,Vector3.UP*0.094,B.m("tea",Color("392619"),0.18),24)
	B.torus(g,0.026,0.005,Vector3(0.047,0.056,0),steel,Vector3(PI/2,0,0))


