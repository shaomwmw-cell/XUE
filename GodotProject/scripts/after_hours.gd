extends RefCounted

# 夜间值班窗口。统一以玻璃正面中心为基准：病人 +Z，工作人员 -Z。
const B=preload("res://scripts/builder.gd")
const P=preload("res://scripts/pbr.gd")
const M=preload("res://scripts/models.gd")
const ACTOR=Vector3(22.4,0,-22.958)
var nurse:Node3D
var head:MeshInstance3D
var pen:MeshInstance3D
var key_light:OmniLight3D
var key_tube:StandardMaterial3D
var wood:Material
var metal:Material
var edge:Material
var ivory:Material
var telephone:Node3D
var receiver:Node3D
var tether:MeshInstance3D
var pilot:StandardMaterial3D
var notified:=false
var picked_up:=false
var line_time:=0.0
var time:=0.0
var window_time:=-1.0

func group(parent:Node3D,p:Vector3)->Node3D:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=p
	return g

func build(room:Node3D,rounds)->void:
	metal=B.m("frame_edge",Color("968c71"),0.53,0.53)
	edge=B.m("service_enamel",Color("45625c"),0.51,0.11)
	wood=P.get_mat("wood",Vector2(2.0,1),Color("896448"))
	ivory=B.m("index_card",Color("e3dac2"))
	for x in [-22.4,22.4]:
		workroom(room,x,rounds)
	actor(room)
	lobby(room)
	phone(room)
	var point:=group(telephone,Vector3(0,0.137,0))
	rounds.register("night_line",point,"接听导诊台内线","导诊台 · 失联的分机","听筒里只有摩擦声。三下，停了一会儿，又是三下。\n\n压在电话底下的分机表上，307 被红笔圈了出来。背面写着：\n「遇到无人应答，去收费处，轻敲玻璃。不要报自己的姓名。」")
	reset()

func workroom(room:Node3D,x:float,rounds)->void:
	var cash:=x>0
	var g:=group(room,Vector3(x,0,-22.265))
	g.name="struct_booth_"+("02" if cash else "01")
	var paint:=P.aged(P.surface("paint",Vector2.ONE,Color("d4d6c1")),true)
	var span:=2.10 if cash else 3.0
	B.box(g,Vector3(6.4,3.5,0.2),Vector3(0,1.75,-3.19),paint)
	B.box(g,Vector3(6.4,1.175,0.235),Vector3(0,2.9125,-0.243),paint)
	B.box(g,Vector3(6.4,1.055,0.16),Vector3(0,0.5275,-0.229),edge)
	for s in [-1,1]:
		B.box(g,Vector3(3.2-span,2.325,0.23),Vector3(s*(span+3.2)*0.5,1.1625,-0.245),paint)
		B.box(g,Vector3(0.12,3.5,3.23),Vector3(s*3.14,1.75,-1.7),paint)
		B.box(g,Vector3(0.068,1.27,0.084),Vector3(s*span,1.7,0),edge)
		rounds.files(Vector3(x+s*1.93,0,-25.045),0,"结算存根" if cash else "门诊病案")
	B.box(g,Vector3(span*2+0.12,0.104,0.28),Vector3(0,2.311,-0.052),edge)
	B.box(g,Vector3(span*2,0.012,0.028),Vector3(0,2.292,0.093),metal)
	# 拱形票据槽上方保留干净的视距。里面是一张连续的窄工作台。
	B.box(g,Vector3(2*span,0.044,0.315),Vector3(0,1.043,-0.292),wood)
	var pane:=B.m("desk_glass",Color(0.32,0.48,0.43,0.097),0.24)
	pane.metallic_specular=0.045
	pane.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var stops:=[-span,-0.718,0.718,span]
	for i in 3:
		var l:float=stops[i]
		var r:float=stops[i+1]
		var low:=1.289 if i==1 else 1.08
		var mid:=(l+r)/2
		B.box(g,Vector3(r-l,2.27-low,0.012),Vector3(mid,(2.27+low)/2,0),pane).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		B.box(g,Vector3(r-l,0.023,0.043),Vector3(mid,low,0),metal)
		if i!=1:
			var n:=7 if cash else 5
			for j in n:
				var px:=lerpf(l,r,(j+0.5)/n)
				B.cyl(g,0.012,1.19,Vector3(px,1.675,-0.048),metal,10)
			for j in 9:
				B.box(g,Vector3(r-l-0.058,0.017,0.065),Vector3(mid,2.22-j*0.044,-0.123),ivory,Vector3(-0.49,0,0))
			for side in [-1,1]:
				B.cyl(g,0.0026,0.45,Vector3(mid+(r-l)*side*0.332,2.05,-0.10),edge,5)
		if i>0:B.box(g,Vector3(0.049,1.214,0.072),Vector3(l,1.667,0),edge)
	for side in [-1,1]:
		var px:float=side*(span+0.72)*0.5
		B.box(g,Vector3(0.685,0.216,0.026),Vector3(px,1.721,0.032),edge)
		B.label3d(g,("暂 停 服 务" if side>0 else ("退 费" if cash else "病 历 补 办")),Vector3(px,1.721,0.047),0,0.078)
	B.wall_board(g,Vector3(0,1.56,-3.054),1.59,0.93,0,"财务交班" if cash else "夜间值班表")
	M.instance("drawer_cabinet",g,Vector3(0,0,-2.763),0,0.87,1.5,0.55)
	M.instance("medbox",g,Vector3(0.38,0.87,-2.72),0.08,0.24,0.4,0.26)
	M.instance("binder",g,Vector3(-0.27,0.87,-2.74),-0.11,0.14,0.46,0.31)
	M.instance("stool",g,Vector3(0,0,-0.706),0,0.749,0.45,0.44)
	B.torus(g,0.215,0.016,Vector3(0,0.25,-0.364),metal)
	M.instance("wood_chair",g,Vector3(-1.52,0,-1.155),-0.55,0.86)
	if not cash:B.monitor(g,Vector3(1.26,1.065,-0.30),-0.48)
	var light_color:=Color("9ecfd3") if cash else Color("ffd49a")
	B.task_light(g,Vector3(0,2.24,-2.92),not cash)
	B.box(g,Vector3(1.04,0.08,0.19),Vector3(0,2.306,-0.426),edge)
	var tube:=B.m("inner_"+str(x),light_color,0.5,0,null,light_color,1.63)
	B.cyl(g,0.026,1.0,Vector3(0,2.254,-0.417),tube,16,Vector3(0,0,PI/2))
	var lamp:=B.light(g,Vector3(0,2.091,-0.366),light_color,0.59,2.7)
	lamp.shadow_enabled=true
	lamp.light_size=0.125
	lamp.light_specular=0.14
	if cash:
		key_tube=tube
		key_light=lamp
		B.box(g,Vector3(0.343,0.008,0.219),Vector3(0,1.069,-0.274),ivory)
		for i in 8:B.box(g,Vector3(0.3,0.001,0.002),Vector3(0,1.073,-0.35+i*0.022),edge)
		abacus(group(g,Vector3(-1.27,1.065,0.266)))
	else:
		M.instance("binder",g,Vector3(0,1.065,-0.304),0.02,0.097,0.35,0.255)

func abacus(g:Node3D)->void:
	g.rotation.y=0.096
	for x in [-0.191,0.191]:
		B.box(g,Vector3(0.013,0.034,0.212),Vector3(x,0.017,0),wood)
	for z in [-0.101,-0.032,0.101]:
		B.box(g,Vector3(0.375,0.034,0.011),Vector3(0,0.017,z),wood)
	var beads:=MultiMesh.new()
	beads.transform_format=MultiMesh.TRANSFORM_3D
	var mesh:=SphereMesh.new()
	mesh.rings=6
	mesh.radial_segments=12
	mesh.radius=0.0122
	mesh.height=0.018
	mesh.material=B.m("rosewood",Color("6e3820"),0.43)
	beads.mesh=mesh
	beads.instance_count=13*7
	for i in 13:
		var x:=(i-6)*0.028
		B.tube(g,0.0027,Vector3(x,0.017,-0.1),Vector3(x,0.017,0.1),metal)
		for j in 7:
			var z:=-0.084+0.019*j if j<2 else 0.011+0.0186*(j-2)
			if j==1 and i%2:z+=0.017
			if j>=2 and j-2<(i*7+3)%5:z-=0.027
			beads.set_instance_transform(i*7+j,Transform3D(Basis(Vector3.RIGHT,PI/2),Vector3(x,0.017,z)))
	var batch:=MultiMeshInstance3D.new()
	batch.multimesh=beads
	g.add_child(batch)

func actor(room:Node3D)->void:
	nurse=group(room,ACTOR)
	nurse.name="struct_night_nurse"
	var cloth:=ShaderMaterial.new()
	cloth.shader=preload("res://scripts/tailored.gdshader")
	for k in ["coat","pen","head"]:
		var part:=MeshInstance3D.new()
		part.mesh=load("res://assets/models/watch_"+k+".res")
		part.material_override=cloth
		nurse.add_child(part)
		part.name=k
		if k=="head":
			head=part
			head.position=Vector3(0,1.401,0.102)
		if k=="pen":pen=part

func lobby(room:Node3D)->void:
	# 门诊跨梁和嵌入式灯箱；两根短吊杆落在梁底，导诊箭头指向实际通路。
	var stone:=P.aged(P.surface("paint",Vector2.ONE,Color("a5ada4")),true)
	for z in [-7.16,0.98]:
		B.box(room,Vector3(25.6,0.286,0.344),Vector3(0,3.35,z),stone)
		B.box(room,Vector3(25.6,0.025,0.37),Vector3(0,3.204,z),edge)
	for x in [-5.34,5.66]:
		B.box(room,Vector3(0.29,0.235,12.8),Vector3(x,3.38,-3.2),stone)
		for dx in [-0.057,0.057]:
			B.tube(room,0.029,Vector3(x+dx,3.125,-9.6),Vector3(x+dx,3.125,3.2),metal,12)
		for z in [-8.8,-4.7,-1.1,2.77]:
			B.box(room,Vector3(0.25,0.025,0.034),Vector3(x,3.079,z),edge)
			for s in [-1,1]:B.cyl(room,0.006,0.191,Vector3(x+s*0.11,3.17,z),metal)
	var g:=group(room,Vector3(0.13,2.619,-3.94))
	for x in [-1.86,1.86]:B.cyl(g,0.01,0.657,Vector3(x,0.55,0),metal)
	B.box(g,Vector3(4.39,0.486,0.17),Vector3.ZERO,edge)
	var dark:=B.m("directory",Color("193733"),0.5,0.1,null,Color("1b4847"),0.56)
	var strip:=B.m("lightbox",Color("faf0c8"),0.44,0,null,Color("ffe5b7"),1.45)
	for s in [-1,1]:
		var yaw:=0.0 if s>0 else PI
		B.box(g,Vector3(4.31,0.409,0.02),Vector3(0,0,0.086*s),dark)
		var faces:=["←  候诊","正 门  ↑","处置  →"] if s>0 else ["值班室  →","导 诊 台","←  电梯厅"]
		for j in 3:
			B.label3d(g,faces[j],Vector3(1.42*(j-1),0,0.099*s),yaw,0.189,Color("ffedc4"))
		for x in [-0.702,0.702]:B.box(g,Vector3(0.009,0.25,0.015),Vector3(x,0,0.093*s),ivory)
	B.box(g,Vector3(3.95,0.02,0.086),Vector3(0,-0.248,0),strip)
	B.light(g,Vector3(0,-0.35,0),Color("ffdfae"),0.49,3.86)
	# 天花板的维修管线随急诊通道延伸，避开顶灯和出口。
	for x in range(-32,32,4):
		for i in 2:
			var q:=Vector3(x,3.22,19.54+0.175*i)
			B.tube(room,0.051,q,q+Vector3.RIGHT*4,edge if i==0 else metal,14)
			B.tube(room,0.063,q+Vector3.RIGHT*1.43,q+Vector3.RIGHT*1.52,metal,16)
		B.box(room,Vector3(0.044,0.035,0.42),Vector3(x+2,3.15,19.61),metal)
		for z in [19.444,19.8]:B.cyl(room,0.008,0.35,Vector3(x+2,3.325,z),edge)
	# 柜台上的红色指示灯和灯罩的反射，给入口处的声音一个可见的来源。
	B.light(room,Vector3(-0.21,1.41,-0.53),Color("eaa375"),0.17,1.86)

func phone(room:Node3D)->void:
	telephone=group(room,Vector3(-0.188,0.96,-0.639))
	telephone.rotation.y=0.19
	var shell:=B.m("bakelite",Color("643631"),0.37,0.06)
	var black:=B.m("cord",Color("292725"),0.61)
	var g:=telephone
	B.box(g,Vector3(0.248,0.028,0.222),Vector3(0,0.016,0),black)
	B.box(g,Vector3(0.235,0.072,0.216),Vector3(0,0.052,0),shell,Vector3(0.182,0,0))
	var face:=group(g,Vector3(0,0.084,0.023))
	face.rotation.x=0.182
	B.cyl(face,0.077,0.009,Vector3.UP*0.003,black,32)
	B.cyl(face,0.068,0.009,Vector3.UP*0.009,metal,40)
	B.cyl(face,0.033,0.005,Vector3.UP*0.015,ivory,32)
	B.label3d(face,"307",Vector3.UP*0.018,0,0.021,Color("392924")).rotation.x=-PI/2
	for i in 10:
		var a:=i*0.52+0.85
		B.cyl(face,0.009,0.003,Vector3(sin(a)*0.052,0.014,-cos(a)*0.052),black,16)
	for x in [-0.079,0.079]:
		B.box(g,Vector3(0.023,0.065,0.07),Vector3(x,0.104,-0.067),shell)
	receiver=group(g,Vector3(0,0.138,-0.062))
	tether=B.cyl(g,0.003,1,Vector3.ZERO,black,8)
	B.box(receiver,Vector3(0.197,0.032,0.044),Vector3(0,0.018,0),shell)
	for side in [-1,1]:
		var q:=Vector3(side*0.107,0,0)
		B.sph(receiver,1,q,shell,Vector3(0.043,0.035,0.041))
		B.cyl(receiver,0.042,0.014,q-Vector3.UP*0.017,black,20)
	var prev:=Vector3(-0.105,0.059,-0.07)
	for i in 42:
		var t:float=(i+1)/42.0
		var p:=Vector3(-0.148-0.052*sin(t*PI)+0.007*cos(6.0*i/3.0),0.055+0.007*sin(i*2.0)-0.027*sin(PI*t),-0.07+0.156*t)
		B.tube(g,0.003,prev,p,black)
		prev=p
	B.tube(g,0.003,prev,Vector3(-0.11,0.046,0.078),black)
	pilot=B.m("call_indicator",Color("ba3825"),0.42,0,null,Color("ff310d"),2)
	B.sph(g,0.009,Vector3(0.094,0.081,0.055),pilot)

func reset()->void:
	lift_time=-1
	pose_lift(-1)
	notified=false
	picked_up=false
	window_time=-1
	line_time=0
	time=0
	nurse.show()
	head.rotation=Vector3(0.61,-0.14,0.05)
	pen.position=Vector3.ZERO
	receiver.position=Vector3(0,0.138,-0.062)
	receiver.rotation=Vector3.ZERO
	move_cord()
	pilot.emission_energy_multiplier=1.12
	set_work_light(0.27)

func set_work_light(amount:float)->void:
	key_light.light_energy=amount*0.81
	key_tube.emission_energy_multiplier=amount*1.74

func move_cord()->void:
	var a:=receiver.transform*Vector3(-0.116,-0.012,0.0)
	var b:=Vector3(-0.105,0.059,-0.07)
	var axis:=a-b
	tether.transform=Transform3D(Basis(Quaternion(Vector3.UP,axis.normalized()))*Basis.from_scale(Vector3(1,axis.length(),1)),(a+b)*0.5)

func answer(audio)->void:
	picked_up=true
	pilot.emission_energy_multiplier=0
	audio.stop_at("phone")
	audio.at("line",telephone.global_position,0.88)

func knock(audio)->void:
	window_time=0
	audio.at("knock",ACTOR+Vector3(0,1.52,0.7))

# 返回 true 仅在灯二次点亮时发生；读档/重开不保留计时器或延迟回调。
func tick(dt:float,eye:Vector3,audio)->bool:
	time+=dt
	if lift_time>=0:
		lift_time+=dt
		if lift_time>2.33:
			lift_time=-1.0
			pose_lift(-1)
			return true
		pose_lift(lift_time)
	if not picked_up:
		pilot.emission_energy_multiplier=1.7+1.32*sin(time*4)
		if not notified and time>1.5 and eye.distance_to(telephone.global_position)<4.6:
			notified=true
			audio.at("phone",telephone.global_position,0.76)
	elif line_time<1.68:
		line_time=minf(1.68,line_time+dt)
		var lift:=smoothstep(0,0.38,line_time)-smoothstep(1.37,1.68,line_time)
		receiver.position=Vector3(0,0.138,-0.062)+Vector3(0.036,0.16,0.06)*lift
		receiver.rotation.z=lift*0.55
		move_cord()
		if line_time>=1.68:return true
	if not nurse.visible and window_time<0:return false
	var look:=smoothstep(0.44,1.32,window_time)
	var writing:=1.0-smoothstep(0.05,0.38,window_time)
	pen.position=Vector3(0.009*sin(time*4.5),0.001*absf(sin(time*17)),0.005*sin(time*18))*writing
	head.position.y=1.401+0.002*sin(time*1.8)
	head.rotation.x=lerpf(0.61+0.018*sin(time*3.0),-0.112,look)
	head.rotation.z=lerpf(0.042,-0.23,look)
	head.rotation.y=lerpf(-0.17,clampf(atan2(eye.x-ACTOR.x,eye.z-ACTOR.z),-0.82,0.82),look)
	if window_time<0:return false
	var prev:=window_time
	window_time+=dt
	if prev<0.42 and window_time>=0.42:audio.at("cloth",ACTOR+Vector3.UP*1.23)
	if prev<1.88 and window_time>=1.88:
		nurse.hide()
		audio.at("relay",ACTOR+Vector3.UP*2.2)
	set_work_light(0.0 if window_time>=1.88 else 1.0)
	if window_time>2.18:
		set_work_light(0.58)
		window_time=-1.0
		return true
	return false


var lift_leaves:Array[Node3D]=[]
var lift_key:MeshInstance3D
var lift_display:Label3D
var spill:OmniLight3D
var backlit:StandardMaterial3D
var lift_time:=-1.0

func lift_gate(room:Node3D,ex:float,ez:float)->void:
	var g:=group(room,Vector3(ex,0,ez))
	g.name="struct_lift"
	var steel:=ShaderMaterial.new()
	steel.shader=preload("res://scripts/brushed.gdshader")
	var polished:=B.m("footguard",Color("686760"),0.52,0.32)
	var rubber:=B.m("seal",Color("1c2421"),0.81)
	backlit=B.m("lantern_beyond",Color("151a17"),0.6,0,null,Color("ffcb82"),0)
	B.box(g,Vector3(0.19,2.616,0.016),Vector3(0,1.353,0),backlit)
	spill=B.light(g,Vector3(0,1.14,0.18),Color("ffcf90"),0,3.56)
	spill.light_specular=0.14
	for side in [-1,1]:
		var leaf:=group(g,Vector3(0.6*side,0,0))
		lift_leaves.append(leaf)
		B.box(leaf,Vector3(1.187,2.63,0.079),Vector3(0,1.35,0.042),steel)
		B.box(leaf,Vector3(0.012,2.618,0.042),Vector3(-0.593*side,1.35,0.062),rubber)
		B.box(leaf,Vector3(0.026,2.62,0.011),Vector3(-0.565*side,1.35,0.089),polished)
		B.box(leaf,Vector3(1.118,0.224,0.013),Vector3(0,0.155,0.088),polished)
		for x in [-0.512,-0.17,0.17,0.512]:
			for y in [0.067,0.245]:
				B.cyl(leaf,0.005,0.006,Vector3(x,y,0.097),rubber,8,Vector3(PI/2,0,0))
		for y in [0.924,0.956]:
			B.box(leaf,Vector3(1.158,0.009,0.007),Vector3(0,y,0.085),polished)
		B.box(leaf,Vector3(0.45,0.117,0.006),Vector3(0,1.64,0.085),rubber)
		B.label3d(leaf,"当 心 夹 手" if side>0 else "请 勿 倚 靠",Vector3(0,1.64,0.09),0,0.052,Color("e4c494"))
	lift_display=B.label3d(g,"03:00",Vector3(0,2.98,0.095),0,0.113,Color("300f0d"))

func call_lift(audio)->void:
	lift_time=0
	audio.at("lift",Vector3(3.2,1.2,6.73),0.84)

func pose_lift(t:float)->void:
	var amount:=smoothstep(.22,.87,t)-smoothstep(1.48,2.06,t)
	var travel:=amount*(.076+.001*sin(t*43))
	lift_leaves[0].position.x=-.60-travel
	lift_leaves[1].position.x=.60+travel
	lift_display.text="B1" if t>1.06 else ("4F" if t>=0 else "03:00")
	lift_key.position.z=.023 if t>=0 and t<.56 else .034
	spill.light_energy=.82*amount
	backlit.emission_energy_multiplier=2.9*amount


