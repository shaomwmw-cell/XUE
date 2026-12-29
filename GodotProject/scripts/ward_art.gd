extends RefCounted

const B = preload("res://scripts/builder.gd")
const M = preload("res://scripts/models.gd")
const P = preload("res://scripts/pbr.gd")

# SurfaceTool 网格：两面布料，局部法线随褶皱变化。
static func fabric(parent:Node3D,pos:Vector3,size:Vector3,material:Material,vertical:bool=false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 96 if vertical else 32
	var ny := 16
	for j in ny+1:
		var v := float(j)/ny
		for i in nx+1:
			var u := float(i)/nx
			var x := (u-0.5)*size.x
			var wave := sin(x*29.0 + 0.6*sin(6*x+v*2))
			var p := Vector3(x,(1-v)*size.y,0)
			if vertical:
				p.z = (0.038+0.016*v)*wave + 0.009*sin(58*x)
				p.y += 0.019*sin(x*9)*v
			else:
				var puff := pow(maxf(0,sin(PI*u)*sin(PI*v)),0.38)
				p.z = size.z*(v-0.5)*(0.93+0.07*sin(PI*u))
				p.x *= 0.93+0.07*sin(PI*v)
				p.y = size.y*(0.14+0.86*puff) + puff*(wave*0.007+0.006*sin(40*p.z+u*7))
			st.set_uv(Vector2(u,v))
			st.add_vertex(p)
			if i*j>0:
				var k := j*(nx+1)+i
				for idx in [k-nx-2,k-nx-1,k,k-nx-2,k,k-1]:
					st.add_index(idx)
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.position = pos
	var mat := material.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	parent.add_child(mesh)
	return mesh

static func drape(parent:Node3D,pos:Vector3,length:float,axis:String) -> void:
	var g := Node3D.new()
	parent.add_child(g)
	g.position=pos
	if axis=="z": g.rotation.y=PI/2
	var steel := B.m("nickel",Color("86918e"),0.36,0.65)
	B.tube(g,0.014,Vector3.LEFT*length/2,Vector3.RIGHT*length/2,steel,12)
	for side in [-1,1]:
		var anchor:Vector3 = Vector3.RIGHT*side*(length/2-0.07)
		B.tube(g,0.009,anchor,anchor+Vector3.UP*(3.5-pos.y),steel)
	var w := length*0.63
	var center := -(length-w)/2+0.04
	for i in 10:
		B.torus(g,0.034,0.004,Vector3(center+w*(i/9.0-0.5),-0.022,0),steel,Vector3(0,0,PI/2))
	fabric(g,Vector3(center,0.15-pos.y,0),Vector3(w,pos.y-0.19,0),B.m("linen",Color("91b7ac"),0.96),true)
	g.set_meta("footprint",AABB(Vector3(center-w/2,-pos.y,-0.065),Vector3(w,2.4,0.13)))

static func stand(parent:Node3D,pos:Vector3) -> void:
	var g := Node3D.new()
	parent.add_child(g)
	g.position=pos
	g.set_meta("footprint",AABB(Vector3(-0.22,0,-0.22),Vector3(0.44,1.8,0.44)))
	var steel := B.m("nickel",Color("86918e"),0.36,0.65)
	var rubber := B.m("rubber",Color("313737"))
	var milk := B.m("saline",Color("bcdbd6"),0.21)
	for i in 5:
		var v := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5)*0.235
		B.tube(g,0.014,Vector3.UP*0.12,v+Vector3.UP*0.062,steel,10)
		B.cyl(g,0.034,0.021,v+Vector3.UP*0.034,rubber,16,Vector3(PI/2,0,0))
	B.cyl(g,0.019,0.93,Vector3.UP*0.56,steel)
	B.cyl(g,0.012,0.86,Vector3.UP*1.44,steel)
	B.cyl(g,0.029,0.064,Vector3.UP, rubber)
	B.tube(g,0.008,Vector3(-0.17,1.86,0),Vector3(0.17,1.86,0),steel)
	for side in [-1,1]:
		B.torus(g,0.032,0.004,Vector3(side*0.14,1.83,0),steel,Vector3(PI/2,0,0))
	B.cyl(g,0.052,0.18,Vector3(0.14,1.71,0),milk,24)
	B.sph(g,1,Vector3(0.14,1.62,0),milk,Vector3(0.052,0.034,0.052))
	B.cyl(g,0.054,0.078,Vector3(0.14,1.71,0),B.m("label",Color("e9e7d2")),24)
	B.cyl(g,0.016,0.064,Vector3(0.14,1.57,0),rubber)
	var prev := Vector3(0.14,1.54,0)
	for i in range(1,21):
		var t := i/20.0
		var p := Vector3(0.14+0.18*t,1.54-0.62*t-0.63*sin(PI*t),0.09*sin(t*TAU))
		B.tube(g,0.003,prev,p,milk)
		prev=p

	batch_tubes(g)

static func vial(parent:Node3D,pos:Vector3,id:int) -> void:
	var scale := [1.0,0.79,1.22][id%3] as float
	var amber := B.m("vial_glass",Color("783e1b") if id%3!=1 else Color("336160"),0.23,0.14)
	var paper := B.m("paper_strip",Color("e4ddbd"))
	var cap := B.m("seal",Color("943e2e") if id%2 else Color("d9d9c8"),0.41)
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=pos
	g.scale=Vector3.ONE*scale
	B.cyl(g,0.043,0.126,Vector3.UP*0.063,amber,20)
	B.sph(g,1,Vector3.UP*0.126,amber,Vector3(0.043,0.026,0.043))
	B.cyl(g,0.024,0.026,Vector3.UP*0.152,amber,20)
	B.cyl(g,0.029,0.023,Vector3.UP*0.17,cap,20)
	B.cyl(g,0.044,0.068,Vector3.UP*0.069,paper,20)
	B.cyl(g,0.0445,0.006,Vector3.UP*0.09,cap,20)

static func stock(parent:Node3D,pos:Vector3,id:int) -> void:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=pos
	g.rotation.y=PI/2
	var items:= ["葡萄糖","氯化钠","维生素 C","碘 酊"]
	for i in 4:
		var p:=Vector3((i-1.5)*0.148,0,0.049+0.02*sin(id+i))
		if id%3==0 or (id+i)%5==0:
			vial(g,p,id+i)
		else:
			var h:=0.115+0.035*(id%3)
			var dye:=B.m("print",Color("256466") if id%2 else Color("993831"))
			B.box(g,Vector3(0.137,h,0.092),p+Vector3.UP*h/2,B.m("card",Color("ddd6b6")))
			B.box(g,Vector3(0.136,0.022,0.002),p+Vector3(0,0.029,0.046),dye)
			B.label3d(g,items[id%4],p+Vector3(0,h*0.63,0.048),0,0.021,Color("243633"))


static func station(parent:Node3D,x:float,z:float,heading:float,title:String) -> void:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=Vector3(x,0,z)
	g.rotation.y=heading
	M.instance("office_desk",g,Vector3.ZERO,0,0.79,1.68,0.76)
	M.instance("wood_chair",g,Vector3(0.12,0,0.83),PI-0.19,0.86,0.47,0.5)
	M.instance("desk_lamp",g,Vector3(-0.54,0.79,-0.06),0.4,0.48,0.41,0.39)
	M.instance("binder",g,Vector3(0,0.79,0.05),-0.15,0.044,0.36,0.28)
	M.instance("drawer_cabinet",g,Vector3(1.25,0,0),0,0.91,0.67,0.61)
	M.instance("medbox",g,Vector3(1.25,0.91,0),0,0.23,0.38,0.26)
	B.light(g,Vector3(-0.47,1.11,0.14),Color("ffd192"),0.18,1.88)
	B.box(g,Vector3(0.47,0.135,0.04),Vector3(0.48,0.86,0.25),B.m("enamel",Color("285754"),0.38))
	B.label3d(g,title,Vector3(0.48,0.86,0.273),0,0.066)

static func dress(parent:Node3D) -> void:
	station(parent,-29.8,-17.5,PI/2,"病案登记")
	station(parent,15.6,-20.8,0,"票据复核")
	station(parent,-30.4,-6.6,PI/2,"分诊登记")
	station(parent,-17.2,14.8,PI,"处方复核")
	station(parent,17.5,14.8,PI,"交接记录")
	# 病案存储区、财务室靠墙档案柜
	for x in [-31.52,31.52]:
		for z in [-21.2,-19.94,-15.22,-13.98]:
			M.instance("wood_cabinet",parent,Vector3(x,0,z),-signf(x)*PI/2,1.97,1.19,0.54)
	for x in [-26.4,17.2,26.7]:
		M.instance("bench",parent,Vector3(x,0,-15.3),PI,0.81,2.36,0.54)
		M.instance("bench",parent,Vector3(x,0,-16.85),PI,0.81,2.36,0.54)
	for x in [-22.4,22.4]:
		M.instance("stool",parent,Vector3(x+1.2,0,-21.23),0,0.46)
		M.instance("binder",parent,Vector3(x-0.57,1.065,-22.0),0.12,0.045,0.31,0.25)
		B.task_light(parent,Vector3(x,2.25,-22.0),x<0)
	# 候诊、观察、处置
	for z in [-7.5,-5.7,-3.9]:
		M.instance("bench",parent,Vector3(-21.3,0,z),PI,0.82,2.48,0.54)
	M.instance("wheelchair",parent,Vector3(-18.1,0,-3.44),-0.5,0.96)
	M.instance("wheelchair",parent,Vector3(-30.75,0,-0.44),1.25,0.94)
	for x in [25.71,30.96]:
		M.instance("drawer_cabinet",parent,Vector3(x,0,-9.11),0,0.89,1.13,0.62)
		M.instance("medbox",parent,Vector3(x+0.15,0.89,-9.09),0,0.22,0.4,0.24)
		vial(parent,Vector3(x-0.29,0.89,-8.99),int(x))
	for x in [18.1,27.6]:
		B.bed(parent,Vector3(x,0,-7.23))
		M.instance("nightstand",parent,Vector3(x+0.91,0,-7.9),0,0.69,0.54,0.49)
		stand(parent,Vector3(x-0.74,0,-7.42))
		drape(parent,Vector3(x+1.55,2.62,-7.14),2.66,"z")
	M.instance("stool",parent,Vector3(25.73,0,-3.54),0,0.5)
	M.instance("cart",parent,Vector3(27.52,0,-4.7),0.32,0.92,0.86,0.55)
	M.instance("wood_chair",parent,Vector3(25.8,0,10.51),PI,0.85)
	M.instance("sofa",parent,Vector3(21.8,0,15.25),PI,0.86,2.04,0.85)
	M.instance("nightstand",parent,Vector3(23.35,0,15.26),PI,0.64,0.61,0.56)
	M.instance("stool",parent,Vector3(-21.4,0,11.48),0,0.5)
	for x in [-21.4,-20.1,-18.8]:
		M.instance("drawer_cabinet",parent,Vector3(x,0,6.88),0,1.29,1.21,0.54)
		M.instance("medbox",parent,Vector3(x,1.29,6.88),0,0.28,0.47,0.34)
	# 导诊台两侧都可读；留出中央动线
	M.instance("desk_lamp",parent,Vector3(-1.56,0.96,-0.65),0.3,0.5,0.39,0.41)
	M.instance("binder",parent,Vector3(-0.92,0.96,-0.59),0.16,0.045,0.37,0.28)
	B.box(parent,Vector3(1.5,0.3,0.03),Vector3(-0.96,0.62,-0.965),B.m("guide",Color("164e48")))
	B.label3d(parent,"导 诊 台",Vector3(-0.96,0.62,-0.984),PI,0.16)
	for x in [-8.94,8.92]:
		M.instance("bench",parent,Vector3(x,0,8.06),-signf(x)*PI/2,0.82,2.4,0.6)
		M.instance("bench",parent,Vector3(x,0,14.12 if x<0 else 11.33),-signf(x)*PI/2,0.82,2.4,0.6)
	M.instance("wheelchair",parent,Vector3(-6.5,0,7.68),-0.4)
	M.instance("cart",parent,Vector3(-6.91,0,14.73),0.08,0.98,0.97,0.52)
	# 急诊通道沿边停放，主通路净空
	for x in [-28,-17,-10,8,17,27]:
		M.instance("bench",parent,Vector3(x,0,21.93),PI,0.82,2.32,0.54)
	for x in [-24,-14,12,24]:
		M.instance("tool_cart",parent,Vector3(x,0,19.66),0,0.91,0.83,0.49)
		B.wall_board(parent,Vector3(x,1.72,19.25),1.4,0.77,0,"急诊留观" if x<0 else "转运须知")
	for x in [-29,-20,18,29]:
		M.instance("wheelchair",parent,Vector3(x,0,19.85),0.3,0.91)




# 一体冲压靠背的三人候诊椅。型面沿座深采样，端部向下卷边。
static func seats(parent:Node3D,pos:Vector3,heading:float) -> void:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=pos
	g.rotation.y=heading
	g.set_meta("footprint",AABB(Vector3(-0.93,0,-0.30),Vector3(1.86,0.86,0.60)))
	var steel:=B.m("brushed",Color("9caaa7"),0.37,0.63)
	var enamel:=B.m("waiting_enamel",Color("397678"),0.44,0.23)
	var edge:=B.m("rim_strip",Color("1c3438"),0.62)
	B.tube(g,0.039,Vector3(-0.88,0.345,0),Vector3(0.88,0.345,0),steel,16)
	for x in [-0.64,0.64]:
		for sign_z in [-1,1]:
			var foot:=Vector3(x,0.034,sign_z*0.23)
			B.tube(g,0.026,Vector3(x,0.34,0),foot,steel,12)
			B.cyl(g,0.042,0.032,Vector3(x,0.016,foot.z),edge)
	var profile:=[Vector2(0.27,0.38),Vector2(0.26,0.418),Vector2(0.23,0.441),Vector2(0.12,0.438),Vector2(-0.10,0.428),Vector2(-0.15,0.44),Vector2(-0.182,0.47),Vector2(-0.20,0.53),Vector2(-0.215,0.66),Vector2(-0.255,0.826),Vector2(-0.27,0.85),Vector2(-0.292,0.85)]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in profile.size():
		for i in 11:
			var u:=i/10.0
			var lip:=pow(absf(2*u-1),3)*0.028
			var p:=Vector3((u-0.5)*0.56,profile[j].y,profile[j].x)
			p+=Vector3.UP*lip if j<6 else Vector3.BACK*lip
			st.set_uv(Vector2(u,j/11.0))
			st.add_vertex(p)
			if i*j>0:
				var k:=j*11+i
				for idx in [k-12,k,k-11,k-12,k-1,k]:st.add_index(idx)
	st.generate_normals()
	var surface:=st.commit()
	enamel.cull_mode=BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var seat:=MeshInstance3D.new()
		g.add_child(seat)
		seat.position.x=(i-1)*0.619
		seat.mesh=surface
		seat.material_override=enamel
		for x in [-0.278,0.278]:
			var prev:=Vector3.ZERO
			for j in profile.size():
				var p:=Vector3(x,profile[j].y,profile[j].x)
				p+=Vector3.UP*0.028 if j<6 else Vector3.BACK*0.028
				if j>0:B.tube(seat,0.011,prev,p,steel,8)
				prev=p
		for x in [-0.19,0.19]:
			B.tube(seat,0.016,Vector3(x,0.35,0),Vector3(x,0.432,0),steel)
	for x in [-0.92,0.92]:
		B.tube(g,0.017,Vector3(x,0.35,0),Vector3(x,0.614,0.16),steel,12)
		B.tube(g,0.017,Vector3(x,0.614,0.16),Vector3(x,0.614,-0.18),steel,12)
		B.tube(g,0.023,Vector3(x,0.614,0.135),Vector3(x,0.614,-0.154),edge,12)

	batch_tubes(g)

static func headwall(parent:Node3D,x:float,number:String) -> void:
	var g:=Node3D.new()
	g.position=Vector3(x,1.36,-9.506)
	parent.add_child(g)
	var ivory:=B.m("ivory",Color("d3d0b7"),0.46)
	var blue:=B.m("port",Color("225764"),0.36,0.26)
	B.box(g,Vector3(1.72,0.193,0.127),Vector3.ZERO,ivory)
	B.box(g,Vector3(1.70,0.033,0.01),Vector3(0,-0.056,0.064),blue)
	for i in 3:
		var p:=Vector3(-0.59+i*0.146,0.02,0.073)
		B.cyl(g,0.051,0.03,p,blue if i!=2 else B.m("oxygen",Color("23744c")),24,Vector3(PI/2,0,0))
		B.cyl(g,0.026,0.04,p,ivory,20,Vector3(PI/2,0,0))
		B.cyl(g,0.014,0.046,p,blue,20,Vector3(PI/2,0,0))
	B.box(g,Vector3(0.32,0.2,0.03),Vector3(0,0.39,-0.07),blue)
	B.label3d(g,number+" 床",Vector3(0,0.39,-0.049),0,0.091)
	B.label3d(g,"呼 叫",Vector3(0.34,0.013,0.066),0,0.048,Color("1a3435"))
	B.cyl(g,0.037,0.03,Vector3(0.54,0.015,0.07),B.m("call",Color("b6422a")),20,Vector3(PI/2,0,0))

static func scales(parent:Node3D,p:Vector3) -> void:
	var metal:=B.m("scales",Color("a09265"),0.38,0.66)
	var base:=B.m("scale_base",Color("334846"),0.39,0.21)
	B.cyl(parent,0.114,0.036,p+Vector3.UP*0.018,base,28)
	B.cyl(parent,0.016,0.36,p+Vector3.UP*0.205,metal,20)
	B.tube(parent,0.012,p+Vector3(-0.265,0.36,0),p+Vector3(0.265,0.36,0),metal,16)
	B.sph(parent,0.029,p+Vector3.UP*0.369,metal)
	for side in [-1,1]:
		var c:=p+Vector3(0.249*side,0.134,0)
		var pan:=B.cyl(parent,0.103,0.035,c,metal,36)
		(pan.mesh as CylinderMesh).bottom_radius=0.058
		B.torus(parent,0.102,0.004,c+Vector3.UP*0.017,metal)
		for i in 3:
			B.tube(parent,0.002,c+Vector3.UP*0.227,c+Vector3.UP*0.017+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3)*0.10,metal)

static func oxygen(parent:Node3D,p:Vector3) -> void:
	var enamel:=B.m("oxygen_blue",Color("34748e"),0.39,0.2)
	var bronze:=B.m("valve",Color("b18b53"),0.31,0.54)
	B.cyl(parent,0.119,1.08,p+Vector3.UP*0.54,enamel,32)
	B.sph(parent,0.119,p+Vector3.UP*1.08,enamel)
	B.cyl(parent,0.122,0.117,p+Vector3.UP*0.89,B.m("tank_label",Color("e5ded2")),32)
	B.label3d(parent,"氧 气",p+Vector3(0,0.89,0.124),0,0.043,Color("174155"))
	B.cyl(parent,0.031,0.128,p+Vector3.UP*1.22,bronze)
	B.torus(parent,0.053,0.009,p+Vector3.UP*1.28,bronze)
	B.tube(parent,0.011,p+Vector3(-0.055,1.28,0),p+Vector3(0.055,1.28,0),bronze)
	B.tube(parent,0.013,p+Vector3.UP*1.231,p+Vector3(0.085,1.231,0),bronze)
	B.cyl(parent,0.043,0.036,p+Vector3(0.09,1.231,0),B.m("gauge",Color("dfddc9")),24,Vector3(PI/2,0,0))
	B.tube(parent,0.003,p+Vector3(0.09,1.231,0.019),p+Vector3(0.071,1.253,0.019),bronze)


# 合并同材质管件，避免每个折弯段各提交一次绘制。
static func batch_tubes(g:Node3D) -> void:
	var batches:Dictionary={}
	var transforms:Dictionary={}
	for child in g.find_children("*","MeshInstance3D",true,false):
		if not child.mesh is CylinderMesh:continue
		var mat:Material=child.material_override
		if not batches.has(mat):
			batches[mat]=[]
			transforms[mat]=[]
		batches[mat].append(child)
		transforms[mat].append(g.global_transform.affine_inverse()*child.global_transform)
	for mat in batches:
		if batches[mat].size()<4:continue
		var st:=SurfaceTool.new()
		for i in batches[mat].size():
			var piece:MeshInstance3D=batches[mat][i]
			st.append_from(piece.mesh,0,transforms[mat][i])
			piece.free()
		var combined:=MeshInstance3D.new()
		combined.mesh=st.commit()
		combined.material_override=mat
		g.add_child(combined)



static func vestibule(parent:Node3D,pos:Vector3,angle:float,sign_text:String,chain:bool) -> void:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=pos
	g.rotation.y=angle
	var enamel:=B.m("oldgate",Color("456560"),0.56,0.17)
	var steel:=B.m("oldgate_trim",Color("9ca69c"),0.36,0.58)
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://scripts/night_glass.gdshader")
	B.box(g,Vector3(2.96,0.34,0.14),Vector3(0,2.83,0),enamel)
	B.label3d(g,sign_text,Vector3(0,2.83,0.074),0,0.175)
	for side in [-1,1]:
		var x:float=side*0.623
		B.box(g,Vector3(1.24,2.54,0.088),Vector3(x,1.27,0),enamel)
		B.box(g,Vector3(1.065,1.22,0.025),Vector3(x,1.715,0.055),steel)
		B.box(g,Vector3(1.01,1.17,0.024),Vector3(x,1.715,0.071),glass)
		for y in [0.24,0.46,0.68,0.9]:
			B.box(g,Vector3(1.08,0.027,0.013),Vector3(x,y,0.049),steel)
		B.box(g,Vector3(0.103,2.61,0.136),Vector3(side*1.3,1.305,0),steel)
		for y in [0.25,1.3,2.33]:
			B.cyl(g,0.023,0.17,Vector3(side*1.247,y,0.057),steel,12)
		for y in [0.94,1.39]:
			B.tube(g,0.017,Vector3(side*0.146,y,0.04),Vector3(side*0.146,y,0.17),steel,12)
		B.tube(g,0.021,Vector3(side*0.146,0.93,0.17),Vector3(side*0.146,1.4,0.17),steel,16)
	B.box(g,Vector3(2.71,0.087,0.144),Vector3(0,2.58,0),steel)
	if chain:
		var rust:=B.m("chain",Color("7e6347"),0.46,0.62)
		for i in 34:
			var a:=TAU*i/34.0
			var link:=B.torus(g,0.023,0.005,Vector3(0.195*cos(a),1.07+0.105*cos(a),0.127+0.087*sin(a)),rust)
			link.rotation=Vector3(0.0,-a,PI/2 if i%2==0 else 0.0)
		B.torus(g,0.041,0.008,Vector3(0,1.057,0.217),steel,Vector3(PI/2,0,0))
		B.box(g,Vector3(0.104,0.089,0.046),Vector3(0,0.999,0.217),rust)
		B.cyl(g,0.01,0.013,Vector3(0,0.994,0.242),enamel,16,Vector3(PI/2,0,0))
	B.task_light(g,Vector3(0,2.58,0.12),false)

static func entry(parent:Node3D) -> void:
	vestibule(parent,Vector3(0,0,-22.295),0,"门 诊 楼    ·    正 门",true)
	vestibule(parent,Vector3(-31.894,0,20.8),PI/2,"急 诊 抢 救 室",false)
	vestibule(parent,Vector3(31.894,0,20.8),-PI/2,"住 院 部    A 栋",false)
	for side in [-1,1]:
		M.instance("bench",parent,Vector3(side*5.84,0,-17.25),-side*PI/2,0.83,2.81,0.58)
		B.wall_board(parent,Vector3(side*3.69,1.76,-22.35),1.73,0.97,0,"门诊时间" if side<0 else "探视须知")
		M.instance("wheelchair",parent,Vector3(side*3.5,0,-21.25),-side*0.36)
		B.tube(parent,0.013,Vector3(side*1.25,2.77,-13),Vector3(side*1.25,3.5,-13),B.m("wire",Color("3b403f")))
	B.box(parent,Vector3(3.03,0.375,0.085),Vector3(0,2.622,-13),B.m("pointer",Color("214f48"),0.49))
	B.label3d(parent,"← 挂号   |   正门 ↑   |   收费 →",Vector3(0,2.622,-12.954),0,0.149)
	B.label3d(parent,"门诊大厅    ·    分诊台 ↑",Vector3(0,2.622,-13.047),PI,0.15)
	B.task_light(parent,Vector3(0,2.43,-13.0),false)


static func supply_rack(parent:Node3D,p:Vector3,angle:float) -> void:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=p
	g.rotation.y=angle
	g.set_meta("footprint",AABB(Vector3(-0.55,0,-0.21),Vector3(1.1,1.91,0.42)))
	var metal:=P.get_mat("metal",Vector2(1.5,0.55),Color("ced7d4"))
	var steel:=B.m("sterile",Color("a8b5b4"),0.32,0.58)
	var cloth:=B.m("pack",Color("94b3ae"),0.94)
	for x in [-0.53,0.53]:
		for z in [-0.19,0.19]:
			B.cyl(g,0.017,1.89,Vector3(x,0.945,z),steel,12)
			B.cyl(g,0.021,0.043,Vector3(x,0.022,z),B.m("rubber",Color("313737")))
	for i in 5:
		var y:=0.161+i*0.421
		B.box(g,Vector3(1.10,0.032,0.417),Vector3(0,y-0.016,0),metal)
		if i==4:continue
		if i==0 or i==2:
			M.instance("medbox",g,Vector3(-0.24,y,0),0.06,0.25,0.42,0.29)
			for j in 3:
				B.box(g,Vector3(0.343,0.064,0.27),Vector3(0.258,y+0.032+j*0.064,0),cloth,Vector3(0,0.078*j,0))
				B.box(g,Vector3(0.026,0.066,0.278),Vector3(0.258,y+0.032+j*0.064,0),B.m("band",Color("dedecf")),Vector3(0,0.078*j,0))
		else:
			for x in [-0.321,0,0.321]:
				B.cyl(g,0.132,0.221,Vector3(x,y+0.111,0),steel,28)
				for h in [0.013,0.188,0.22]:
					B.cyl(g,0.138,0.011,Vector3(x,y+h,0),metal,28)
				B.torus(g,0.031,0.005,Vector3(x,y+0.225,0),steel,Vector3(PI/2,0,0))
				B.box(g,Vector3(0.05,0.063,0.012),Vector3(x,y+0.19,0.138),steel)
	batch_tubes(g)



