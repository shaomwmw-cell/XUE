extends RefCounted
class_name Builder

const TextureGen = preload("res://scripts/texture_gen.gd")
const Models = preload("res://scripts/models.gd")
const P = preload("res://scripts/pbr.gd")

# 程序化 3D 建模：房间结构 + 家具 + 管线 + 细节道具
const CELL := 3.2
# 高模开关：AI 生成的 PBR GLB 面数与体积较大（40MB+），移动端默认用同风格精修程序化模型；
# 打包 PC/高配机型时可改为 true 直接切换为 AI 高模。
const USE_AI_LANTERN := false
const USE_AI_DOLL := true
const USE_AI_SHROUD := true
static var mat_cache: Dictionary = {}

static func m(key: String, color: Color, rough: float = 0.88, metal: float = 0.04, tex: Texture = null, emit: Color = Color(0, 0, 0), emit_energy: float = 0.0) -> StandardMaterial3D:
	var ck := "%s|%.3f,%.3f,%.3f,%.3f|%.2f|%.2f|%s|%.2f" % [
		key, color.r, color.g, color.b, color.a, rough, metal,
		"T" if tex != null else "-", emit_energy]
	if mat_cache.has(ck):
		return mat_cache[ck]
	var mm := StandardMaterial3D.new()
	mm.albedo_color = color
	mm.roughness = rough
	mm.metallic_specular = 0.23 if metal<0.18 and rough>0.42 else 0.41
	mm.metallic = metal
	if tex != null:
		mm.albedo_texture = tex
	if emit != Color(0, 0, 0):
		mm.emission_enabled = true
		mm.emission = emit
		mm.emission_energy_multiplier = emit_energy
	mat_cache[ck] = mm
	return mm

# ===== 圆角（倒角）实体：让程序化家具不再是"方块" =====
# 外接 AABB 与 BoxMesh 完全一致，只是把 12 条硬直角切成窄斜面并配盒式 UV，
# 因此布局审计的穿墙/悬空/互穿判定结果不受影响。
static var mesh_cache: Dictionary = {}

# 墙体、地面等建筑结构保持直角，避免相邻墙格倒角后露缝
static func _is_structural(size: Vector3, parent: Node3D) -> bool:
	if parent != null and str(parent.name).begins_with("struct_"):
		return true
	if size.y > 2.8:                      # 全高墙格 / 门洞过梁
		return true
	if size.x > 2.5 and size.z > 2.5:     # 大面积地面 / 顶板
		return true
	return false

static func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, h: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 1e-7:
		return
	if n.dot((a + b + c) / 3.0) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	# 按法线主轴做盒式 UV 投影，保证木纹 / 瓷砖 / 纸张贴图正常显示
	var ax := absf(n.x)
	var ay := absf(n.y)
	var az := absf(n.z)
	for v in [a, c, b]:
		var uv := Vector2.ZERO
		if ax >= ay and ax >= az:
			uv = Vector2(v.z / (2.0 * h.z) + 0.5, v.y / (2.0 * h.y) + 0.5)
		elif ay >= az:
			uv = Vector2(v.x / (2.0 * h.x) + 0.5, v.z / (2.0 * h.z) + 0.5)
		else:
			uv = Vector2(v.x / (2.0 * h.x) + 0.5, v.y / (2.0 * h.y) + 0.5)
		st.set_normal(n)
		st.set_uv(uv)
		st.add_vertex(v)

static func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, h: Vector3) -> void:
	_emit_tri(st, a, b, c, h)
	_emit_tri(st, a, c, d, h)

static func rounded_mesh(size: Vector3) -> ArrayMesh:
	var q := "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if mesh_cache.has(q):
		return mesh_cache[q]
	var h := size * 0.5
	var b := clampf(minf(size.x, minf(size.y, size.z)) * 0.24, 0.002, 0.045)
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.45)
	# 每个角生成 3 个顶点，分别属于 x / y / z 三个主面
	var V: Dictionary = {}
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var k := "%d%d%d" % [sx, sy, sz]
				V[k + "x"] = Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b))
				V[k + "y"] = Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b))
				V[k + "z"] = Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 6 个主面
	for axis in ["x", "y", "z"]:
		for s in [-1, 1]:
			var corners: Array = []
			if axis == "x":
				corners = [[s, -1, -1], [s, 1, -1], [s, 1, 1], [s, -1, 1]]
			elif axis == "y":
				corners = [[-1, s, -1], [1, s, -1], [1, s, 1], [-1, s, 1]]
			else:
				corners = [[-1, -1, s], [1, -1, s], [1, 1, s], [-1, 1, s]]
			var pts: Array = []
			for c in corners:
				pts.append(V["%d%d%d%s" % [c[0], c[1], c[2], axis]])
			_emit_quad(st, pts[0], pts[1], pts[2], pts[3], h)
	# 12 条倒角边（两相邻主面方向在自由轴两端各取一个顶点）
	var axes := ["x", "y", "z"]
	for fi in 3:
		var f: String = axes[fi]
		var o1: String = axes[(fi + 1) % 3]
		var o2: String = axes[(fi + 2) % 3]
		for s1 in [-1, 1]:
			for s2 in [-1, 1]:
				var edge: Array = []
				for sf in [-1, 1]:
					var s := {"x": 0, "y": 0, "z": 0}
					s[f] = sf
					s[o1] = s1
					s[o2] = s2
					var k := "%d%d%d" % [s["x"], s["y"], s["z"]]
					edge.append([V[k + o1], V[k + o2]])
				_emit_quad(st, edge[0][0], edge[0][1], edge[1][1], edge[1][0], h)
	# 8 个角面
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var k := "%d%d%d" % [sx, sy, sz]
				_emit_tri(st, V[k + "x"], V[k + "y"], V[k + "z"], h)
	var am := st.commit() as ArrayMesh
	mesh_cache[q] = am
	return am

# Render resources only: mutable transforms and material overrides stay on the instances.
static var _boxes := {}
static var _tubes := {}
static var _spheres := {}
static var _rings := {}

static func _straight(r:float,h:float,sides:int)->CylinderMesh:
	var key:=Vector3(r,h,sides)
	if _tubes.has(key):return _tubes[key]
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r
	mesh.height=h
	mesh.radial_segments=sides
	mesh.rings=0  # No intermediate height bands on a straight, unbent tube.
	_tubes[key]=mesh
	return mesh

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _is_structural(size, parent):
		if not _boxes.has(size):
			var mesh := BoxMesh.new()
			mesh.size=size
			_boxes[size]=mesh
		mi.mesh=_boxes[size]
	else:
		mi.mesh = rounded_mesh(size)
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# 任意两点之间的圆柱段（绒布绳、链条等柔性物体的分段）
static func tube(parent: Node3D, r: float, a: Vector3, b: Vector3, mat: Material, sides: int = 6) -> MeshInstance3D:
	var d := b - a
	var mi := MeshInstance3D.new()
	mi.mesh = _straight(r,d.length()+0.004,sides)
	var out := _finish(mi, parent, (a + b) * 0.5, Vector3.ZERO, mat)
	out.quaternion = Quaternion(Vector3.UP, d.normalized())
	return out

static func cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, sides: int = 12, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = sides
	mesh.rings = 0
	mi.mesh = mesh
	return _finish(mi, parent, pos, rot, mat)

static func sph(parent: Node3D, r: float, pos: Vector3, mat: Material, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := r
	if not _spheres.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = r
		mesh.height = r * 2.0
		mesh.radial_segments = 14
		mesh.rings = 10
		_spheres[key]=mesh
	mi.mesh=_spheres[key]
	mi.scale = scale
	return _finish(mi, parent, pos, Vector3.ZERO, mat)

static func torus(parent: Node3D, r: float, thick: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := Vector2(r,thick)
	if not _rings.has(key):
		var mesh := TorusMesh.new()
		mesh.rings = 32
		mesh.ring_segments = 10
		mesh.inner_radius = r - thick
		mesh.outer_radius = r + thick
		_rings[key]=mesh
	mi.mesh=_rings[key]
	return _finish(mi, parent, pos, rot, mat)

static func _finish(mi: MeshInstance3D, parent: Node3D, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func light(parent: Node3D, pos: Vector3, color: Color, energy: float, radius: float = 8.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.position = pos
	parent.add_child(l)
	return l

static func spot(parent: Node3D, pos: Vector3, target_pos: Vector3, color: Color, energy: float, angle: float, dist: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_angle = angle
	l.spot_range = dist
	l.position = pos
	parent.add_child(l)
	var marker := Node3D.new()
	marker.position = target_pos
	parent.add_child(marker)
	l.look_at(target_pos, Vector3.UP)
	return l

# ===== 家具与细节 =====

static func desk(parent: Node3D, pos: Vector3, w: float = 2.0, d: float = 0.8, wood: Material = null, metal: Material = null) -> void:
	# 真实 CC0 金属办公桌（Poly Haven 1K PBR），高度锚定 H_DESK=0.815 保证桌面道具不悬空
	Models.instance("office_desk", parent, pos, 0.0, 0.815, w, d)

static func cabinet(parent: Node3D, pos: Vector3, w: float = 1.2, h: float = 2.0, d: float = 0.5, col: Color = Color(0.22, 0.28, 0.25)) -> void:
	Models.instance("cabinet", parent, pos, 0.0, h, w, d)

static func bench(parent: Node3D, pos: Vector3, w: float = 2.6) -> void:
	# 真实长椅模型：按桌面/候诊区的实际宽度缩放，避免窄位仍生成整宽长椅。
	Models.instance("bench", parent, pos, 0.0, 0.82, w)

static func label3d(parent: Node3D, text: String, pos: Vector3, rot_y: float = 0.0, world_h: float = 0.16, color: Color = Color(0.92, 0.90, 0.80)) -> Label3D:
	var lb := Label3D.new()
	lb.text = text
	lb.outline_size = 0
	lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lb.font_size = 64
	lb.pixel_size = world_h / 64.0
	lb.modulate = color
	lb.position = pos
	lb.rotation.y = rot_y
	lb.double_sided = false
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/simhei.ttf"):
		lb.font = load("res://assets/fonts/simhei.ttf") as Font
	parent.add_child(lb)
	return lb

static func bed(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)
	# 老式铁床架：按真实病床宽 0.92m × 长 2.02m 对齐
	Models.instance("bed", g, Vector3.ZERO, 0.0, 0.86, 0.92, 2.02)
	var sheet := m("bedsheet", Color(0.78, 0.78, 0.71), 0.96)
	var pillow := m("pillow", Color(0.86, 0.85, 0.78), 0.96)
	var blanket := m("blanket", Color(0.33, 0.41, 0.37), 0.96)

	# 床垫 + 床单（床架网面 y=0.36）
	box(g, Vector3(0.86, 0.12, 1.94), Vector3(0, 0.42, 0), sheet)
	box(g, Vector3(0.88, 0.025, 1.96), Vector3(0, 0.492, 0), sheet)
	var art = load("res://scripts/ward_art.gd")
	art.fabric(g,Vector3(0,0.501,-0.69),Vector3(0.66,0.122,0.41),pillow)
	art.fabric(g,Vector3(0,0.501,0.36),Vector3(0.893,0.087,1.16),blanket)
	art.fabric(g,Vector3(0,0.524,-0.146),Vector3(0.89,0.052,0.166),pillow)
	return g

static func lantern(parent: Node3D, pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var paper := m("lantern_paper", Color(0.95, 0.89, 0.76), 0.94, 0.02, null, Color(1.0, 0.80, 0.54), 1.35)
	var dark := m("dark_wood", Color(0.14, 0.09, 0.06), 0.88)
	var red := m("red", Color(0.56, 0.09, 0.07), 0.9)
	if USE_AI_LANTERN and ResourceLoader.exists("res://assets/models/ai/white_lantern.glb"):
		Models.instance("ai_lantern", g, Vector3.ZERO, 0.0, 0.62)
		light(g, Vector3(0, -0.06, 0), Color(1.0, 0.76, 0.46), 0.68, 4.62)
		cyl(g, 0.008, 0.30, Vector3(0, 0.47, 0), dark, 6)
		return g
	var shade:=ShaderMaterial.new()
	shade.shader=preload("res://scripts/rice_paper.gdshader")
	sph(g,0.25,Vector3.ZERO,shade,Vector3(0.88,1.26,0.88))
	for side in [-1,1]:
		cyl(g,0.105,0.039,Vector3(0,side*0.303,0),dark,32)
		torus(g,0.101,0.006,Vector3(0,side*0.285,0),red)
	cyl(g,0.006,0.401,Vector3(0,0.52,0),dark,10)
	# 红穗
	cyl(g, 0.025, 0.06, Vector3(0, -0.38, 0), red, 8)
	for i in 7:
		var a := float(i) * TAU / 7.0
		cyl(g, 0.003, 0.22, Vector3(cos(a) * 0.014, -0.51, sin(a) * 0.014), red, 4)
	light(g, Vector3(0, -0.08, 0), Color(1.0, 0.76, 0.46), 0.68, 4.62)
	return g

static func ceiling_lamp(parent: Node3D, pos: Vector3, flicker: bool = false, on: bool = true) -> Node3D:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=pos
	var frame:=m("luminaire",Color("9daba4"),0.65,0.16)
	box(g,Vector3(0.596,0.069,0.596),Vector3.ZERO,frame)
	box(g,Vector3(0.55,0.009,0.55),Vector3(0,-0.036,0),m("recess",Color("404846")))
	var phosphor:=m("strip",Color("a6b8b5"),0.55,0.0,null,Color("b5eee1"),0).duplicate() as StandardMaterial3D
	var tube:MeshInstance3D
	for x in [-0.17,0,0.17]:
		tube=cyl(g,0.024,0.52,Vector3(x,-0.061,0),phosphor,16,Vector3(PI/2,0,0))
	for z in [-0.25,-0.13,0,0.13,0.25]:
		box(g,Vector3(0.575,0.05,0.012),Vector3(0,-0.064,z),frame)
	var beam:=SpotLight3D.new()
	g.add_child(beam)
	beam.position=Vector3(0,-0.104,0)
	beam.rotation.x=-PI/2
	beam.light_color=Color("a2dccf")
	beam.spot_angle=59
	beam.spot_angle_attenuation=0.76
	beam.spot_range=7.1
	beam.spot_attenuation=1.18
	beam.light_energy=1.0 if on else 0.0
	# 顶灯要在已有体积雾里留下可见光柱，而不是只有地面上一个亮斑。
	beam.light_volumetric_fog_energy=0.55
	beam.shadow_enabled=true
	beam.shadow_bias=0.035
	beam.shadow_normal_bias=0.52
	beam.light_size=0.16
	beam.distance_fade_enabled=true
	beam.distance_fade_shadow=13.0
	beam.distance_fade_begin=18.0
	beam.distance_fade_length=5.0
	var fill:=light(g,Vector3(0,-0.17,0),beam.light_color,0.15,4.35)
	fill.light_specular=0
	fill.light_volumetric_fog_energy=0.22
	g.set_meta("fill",fill)
	g.set_meta("light",beam)
	g.set_meta("tube",tube)
	g.set_meta("on",on)
	g.set_meta("flicker",flicker)
	phosphor.emission_energy_multiplier=2.0 if on else 0.0
	return g

static func task_light(parent:Node3D,pos:Vector3,warm:=true)->void:
	var g:=Node3D.new()
	g.position=pos
	parent.add_child(g)
	var tint:=Color("ffbc77") if warm else Color("99d9cf")
	box(g,Vector3(0.86,0.066,0.16),Vector3.ZERO,m("shade",Color("60655e"),0.54,0.28))
	cyl(g,0.024,0.77,Vector3(0,-0.04,0),m("task_tube",tint,0.43,0,null,tint,1.35),20,Vector3(0,0,PI/2))
	var lamp:=light(g,Vector3(0,-0.115,0),tint,0.37,2.8)
	lamp.shadow_enabled=true
	lamp.light_size=0.084
	lamp.light_specular=0.15


static func wall_switch(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)
	var plate := m("switch_plate", Color(0.78, 0.76, 0.68), 0.6)
	var btn := m("switch_btn", Color(0.35, 0.30, 0.25), 0.5)
	box(g, Vector3(0.12, 0.18, 0.025), Vector3.ZERO, plate)
	var rocker:=box(g, Vector3(0.052, 0.082, 0.032), Vector3(0, 0.007, 0.017), btn)
	rocker.rotation.x=0.27
	g.set_meta("rocker",rocker)
	box(rocker,Vector3(0.024,0.005,0.003),Vector3(0,0.024,0.017),m("switch_mark",Color("b55935"),0.5,0,null,Color("ef7c47"),1.1))
	return g

static func vent(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)
	var metal := m("vent", Color(0.30, 0.33, 0.31), 0.6, 0.45)
	box(g, Vector3(0.7, 0.42, 0.04), Vector3.ZERO, metal)
	for i in 6:
		box(g, Vector3(0.62, 0.022, 0.05), Vector3(0, -0.15 + float(i) * 0.06, 0.015), m("black", Color(0.03, 0.03, 0.03)))

static func sink(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)
	var porc := m("porcelain", Color(0.80, 0.82, 0.78), 0.25)
	var metal := m("metal", Color(0.36, 0.39, 0.38), 0.4, 0.7)
	# 四边围出实际凹槽，代替瓷盆表面上的黑色实心贴片。
	var basin_inner := m("sink_inner", Color(0.62, 0.67, 0.64), 0.42)
	box(g, Vector3(0.85, 0.055, 0.55), Vector3(0, 0.765, 0), porc)
	box(g, Vector3(0.65, 0.012, 0.35), Vector3(0, 0.799, 0), basin_inner)
	for sx in [-1.0, 1.0]:
		box(g, Vector3(0.10, 0.15, 0.55), Vector3(sx * 0.375, 0.875, 0), porc)
	for sz in [-1.0, 1.0]:
		box(g, Vector3(0.65, 0.15, 0.10), Vector3(0, 0.875, sz * 0.225), porc)
	cyl(g, 0.035, 0.006, Vector3(0, 0.808, 0.03), metal, 20)
	cyl(g, 0.022, 0.24, Vector3(0, 1.035, -0.21), metal, 16)
	box(g, Vector3(0.04, 0.025, 0.14), Vector3(0, 1.15, -0.15), metal)
	for sx in [-1.0, 1.0]:
		cyl(g, 0.026, 0.025, Vector3(sx * 0.13, 0.965, -0.20), metal, 16)
	var cabinet_mat := m("sink_cabinet", Color(0.36, 0.42, 0.39), 0.78)
	box(g, Vector3(0.68, 0.72, 0.48), Vector3(0, 0.36, 0), cabinet_mat)
	# 两扇柜门的分缝与小型拉手，使台盆有可维护的下柜。
	box(g, Vector3(0.006, 0.56, 0.008), Vector3(0, 0.39, 0.244), metal)
	for sx in [-1.0, 1.0]:
		box(g, Vector3(0.025, 0.10, 0.018), Vector3(sx * 0.07, 0.45, 0.255), metal)

static func fire_extinguisher(parent: Node3D, pos: Vector3) -> void:
	Models.instance("extinguisher", parent, pos)

static func wheelchair(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	Models.instance("wheelchair", parent, pos, rot_y)

static func paper_doll(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)
	if USE_AI_DOLL and ResourceLoader.exists("res://assets/models/ai/paper_doll_mobile.glb"):
		Models.instance("ai_paper_doll", g, Vector3.ZERO, 0.0, 1.32)
		return g
	var paper := m("doll_paper", Color(0.86, 0.80, 0.67), 0.98)
	var paper_shade := m("doll_shade", Color(0.74, 0.68, 0.55), 0.98)
	var red := m("doll_red", Color(0.62, 0.12, 0.10), 0.9)
	var hair := m("doll_hair", Color(0.06, 0.05, 0.05), 0.98)
	var ink := m("doll_ink", Color(0.02, 0.02, 0.02), 0.95)
	var bamboo := m("doll_bamboo", Color(0.42, 0.34, 0.20), 0.9)
	# 竹签支架与纸鞋
	cyl(g, 0.012, 0.9, Vector3(0, 0.45, -0.03), bamboo, 6)
	box(g, Vector3(0.13, 0.06, 0.22), Vector3(-0.11, 0.03, 0.04), paper_shade)
	box(g, Vector3(0.13, 0.06, 0.22), Vector3(0.11, 0.03, 0.04), paper_shade)
	# 纸扎袍服（下摆 + 上身 + 折领）
	box(g, Vector3(0.50, 0.62, 0.16), Vector3(0, 0.37, 0), paper)
	box(g, Vector3(0.42, 0.36, 0.14), Vector3(0, 0.86, 0), paper)
	box(g, Vector3(0.46, 0.05, 0.17), Vector3(0, 0.68, 0), red)
	box(g, Vector3(0.20, 0.14, 0.02), Vector3(0, 1.00, 0.075), red, Vector3(0, 0, PI / 4))
	box(g, Vector3(0.20, 0.14, 0.02), Vector3(0, 1.00, 0.075), red, Vector3(0, 0, -PI / 4))
	# 宽袖双臂
	box(g, Vector3(0.16, 0.56, 0.12), Vector3(-0.29, 0.62, 0), paper, Vector3(0, 0, 0.16))
	box(g, Vector3(0.16, 0.56, 0.12), Vector3(0.29, 0.62, 0), paper, Vector3(0, 0, -0.16))
	box(g, Vector3(0.10, 0.10, 0.08), Vector3(-0.34, 0.34, 0.02), paper_shade)
	box(g, Vector3(0.10, 0.10, 0.08), Vector3(0.34, 0.34, 0.02), paper_shade)
	# 颈部与头（略扁纸面）
	cyl(g, 0.055, 0.10, Vector3(0, 1.09, 0), paper_shade, 8)
	sph(g, 0.16, Vector3(0, 1.24, 0), paper, Vector3(0.92, 1.05, 0.62))
	# 黑发刘海与发髻
	sph(g, 0.165, Vector3(0, 1.28, -0.035), hair, Vector3(0.96, 0.82, 0.62))
	sph(g, 0.065, Vector3(0, 1.40, -0.04), hair, Vector3(1.0, 0.85, 0.8))
	# 墨点双眼、腮红、朱唇
	box(g, Vector3(0.035, 0.022, 0.008), Vector3(-0.055, 1.25, 0.104), ink)
	box(g, Vector3(0.035, 0.022, 0.008), Vector3(0.055, 1.25, 0.104), ink)
	box(g, Vector3(0.04, 0.025, 0.006), Vector3(-0.09, 1.21, 0.098), red)
	box(g, Vector3(0.04, 0.025, 0.006), Vector3(0.09, 1.21, 0.098), red)
	box(g, Vector3(0.035, 0.014, 0.008), Vector3(0, 1.175, 0.104), red)
	# 胸前黄符
	box(g, Vector3(0.10, 0.24, 0.008), Vector3(0, 0.88, 0.078),
		m("doll_talisman", Color(0.84, 0.68, 0.32), 0.96, 0.0, TextureGen.talisman_tex()))
	return g

static func stretcher(parent: Node3D, pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var metal := m("metal", Color(0.48, 0.52, 0.50), 0.45, 0.7)
	var pad := m("pad", Color(0.42, 0.44, 0.40), 0.95)
	var stain := m("stain", Color(0.18, 0.04, 0.03), 0.95)
	if ResourceLoader.exists("res://assets/models/ai/stretcher.glb"):
		Models.instance("ai_stretcher", g, Vector3.ZERO, 0.0, 0.96, 0.84, 2.05)
		# 垫面实测约 y=0.77，血迹与病历卡贴合垫面而非悬浮在护栏上方
		box(g, Vector3(0.36, 0.004, 0.50), Vector3(0.02, 0.775, 0.10), stain)
		return g
	# 精修急救担架车：钢管车架 + 折叠护栏 + 橡胶轮 + 污渍床垫
	box(g, Vector3(0.78, 0.06, 2.02), Vector3(0, 0.78, 0), metal)
	box(g, Vector3(0.72, 0.10, 1.92), Vector3(0, 0.86, 0), pad)
	box(g, Vector3(0.38, 0.008, 0.52), Vector3(0.05, 0.914, 0.15), stain)
	for sx in [-0.36, 0.36]:
		for sz in [-0.86, 0.86]:
			box(g, Vector3(0.045, 0.68, 0.045), Vector3(sx, 0.36, sz), metal)
			cyl(g, 0.11, 0.055, Vector3(sx, 0.11, sz), m("rubber", Color(0.06, 0.06, 0.06)), 12, Vector3(0, 0, PI / 2))
		box(g, Vector3(0.03, 0.03, 1.76), Vector3(sx, 0.28, 0), metal)
		for sz in [-0.55, 0.0, 0.55]:
			box(g, Vector3(0.035, 0.30, 0.035), Vector3(sx + (0.04 if sx > 0 else -0.04), 0.98, sz), metal)
		box(g, Vector3(0.03, 0.03, 1.20), Vector3(sx + (0.04 if sx > 0 else -0.04), 1.13, 0), metal)
	box(g, Vector3(0.78, 0.03, 0.03), Vector3(0, 0.78, -1.02), metal)
	return g

static func red_curtain(parent: Node3D, pos: Vector3, w: float = 4.4, h: float = 2.2) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var ct: Texture = TextureGen.drape_tex()
	var cloth := m("redcloth", Color(1, 1, 1), 0.96, 0.02, ct)
	var frame := m("bronze_frame", Color(0.42, 0.34, 0.20), 0.45, 0.65)
	var glass := m("mirror_glass", Color(0.14, 0.17, 0.17), 0.12, 0.85)
	# 底层镜框与镜面（红布下隐约可见）
	box(g, Vector3(0.025, h - 0.16, w - 0.16), Vector3(0.035, h / 2, 0), glass)
	box(g, Vector3(0.09, h + 0.08, 0.10), Vector3(0, h / 2, -w / 2), frame)
	box(g, Vector3(0.09, h + 0.08, 0.10), Vector3(0, h / 2, w / 2), frame)
	box(g, Vector3(0.09, 0.10, w + 0.10), Vector3(0, h + 0.04, 0), frame)
	box(g, Vector3(0.09, 0.10, w + 0.10), Vector3(0, 0.02, 0), frame)
	var art = load("res://scripts/ward_art.gd")
	var hanging = art.fabric(g,Vector3(-0.063,0.03,0),Vector3(w-0.06,h-0.06,0),cloth,true)
	hanging.rotation.y=-PI/2
	return g

static func pipes(parent: Node3D, pos: Vector3, length: float, axis: String = "z") -> void:
	var metal := m("pipe", Color(0.24, 0.27, 0.25), 0.6, 0.55)
	var rust := m("rust", Color(0.30, 0.16, 0.10), 0.95)
	if axis == "z":
		cyl(parent, 0.055, length, pos, metal, 10, Vector3(PI/2, 0, 0))
		cyl(parent, 0.038, length, pos + Vector3(0.16, 0.04, 0), rust, 8, Vector3(PI/2, 0, 0))
	else:
		cyl(parent, 0.055, length, pos, metal, 10, Vector3(0, 0, PI/2))
		cyl(parent, 0.038, length, pos + Vector3(0, 0.16, 0.14), rust, 8, Vector3(0, 0, PI/2))
	# 管卡
	var steps := int(length / 4.0)
	for i in range(steps + 1):
		var off: float = -length / 2.0 + float(i) * (length / maxf(1.0, float(steps)))
		var p := pos + (Vector3(0, 0, off) if axis == "z" else Vector3(off, 0, 0))
		box(parent, Vector3(0.34, 0.10, 0.08), p + Vector3(0, 0.09, 0), metal)

static func bedside_table(parent: Node3D, pos: Vector3) -> void:
	# 真实 CC0 木质床头柜，外形尺寸对齐原程序化床头柜
	Models.instance("nightstand", parent, pos, 0.0, 0.74, 0.50, 0.44)

static func curtain_rail(parent: Node3D, pos: Vector3, length: float, axis: String = "x") -> void:
	load("res://scripts/ward_art.gd").drape(parent,pos,length,axis)

static func iv_bag(parent: Node3D, pos: Vector3) -> void:
	load("res://scripts/ward_art.gd").stand(parent,pos)

static func wall_board(parent: Node3D, pos: Vector3, w: float = 1.2, h: float = 0.85, rot_y: float = 0.0, title: String = "") -> void:
	# 医院公告栏：铝合金四边框（圆角实体）+ 软木底板 + 泛黄告示纸/图钉 + 中文铭牌 + 挂装五金
	var g := Node3D.new()
	g.name = "notice_board"
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var alu := m("nb_alu", Color(0.58, 0.63, 0.61), 0.36, 0.68)
	var alu_dark := m("nb_alu_dark", Color(0.24, 0.29, 0.28), 0.50, 0.50)
	var cork := m("nb_cork", Color(0.60, 0.55, 0.45), 0.95)
	var ws := int(absf(pos.x*13.7+pos.z*7.3+pos.y*31.1)*100.0)
	var note_m := m("nb_note", Color(0.88, 0.84, 0.70), 0.95,0.0,TextureGen.chart_tex())
	var red_m := m("nb_red", Color(0.56, 0.14, 0.11), 0.9)
	var pin := m("nb_pin", Color(0.72, 0.30, 0.16), 0.50, 0.30)
	# 贴墙背板 + 4 条独立边框（凸出于板面，不再是一整块平板）
	box(g, Vector3(w, h, 0.030), Vector3(0, 0, -0.018), alu_dark)
	var fw := 0.048
	box(g, Vector3(w, fw, 0.070), Vector3(0, h / 2.0 - fw / 2.0, 0), alu)
	box(g, Vector3(w, fw, 0.070), Vector3(0, -h / 2.0 + fw / 2.0, 0), alu)
	box(g, Vector3(fw, h - 2.0 * fw, 0.070), Vector3(-w / 2.0 + fw / 2.0, 0, 0), alu)
	box(g, Vector3(fw, h - 2.0 * fw, 0.070), Vector3(w / 2.0 - fw / 2.0, 0, 0), alu)
	# 软木底板
	box(g, Vector3(w - 0.09, h - 0.09, 0.012), Vector3(0, 0, -0.001), cork)
	for i in 4:
		var pw := minf(w*0.193,0.202+_wr(ws+i*7+1)*0.029)
		var ph := 0.18 + _wr(ws+i*7+2) * 0.10
		var px := (i-1.5)*(w-0.10)*0.25
		var py := -h / 2.0 + 0.262 + (_wr(ws+i*7+3) - 0.5) * 0.086
		box(g, Vector3(pw, ph, 0.006), Vector3(px, py, 0.012), note_m)
		box(g, Vector3(pw, 0.018, 0.008), Vector3(px, py + ph / 2.0 - 0.02, 0.016), red_m)
		sph(g, 0.012, Vector3(px, py + ph / 2.0 - 0.012, 0.022), pin)
	if title != "":
		var hdr_h := 0.16
		var hy := h / 2.0 - hdr_h / 2.0 - 0.055
		box(g, Vector3(w - 0.10, hdr_h, 0.020), Vector3(0, hy, 0.014), alu_dark)
		label3d(g, title, Vector3(0, hy, 0.028), 0.0, 0.082, Color(0.95, 0.94, 0.88))
	# 四角角码 + 顶部挂环 + 底部托脚
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			sph(g, 0.015, Vector3(sx * (w / 2.0 - fw / 2.0), sy * (h / 2.0 - fw / 2.0), 0.040), alu_dark)
		torus(g, 0.032, 0.008, Vector3(sx * (w / 2.0 - 0.20), h / 2.0 + 0.025, -0.010), alu, Vector3(PI / 2.0, 0, 0))
		cyl(g, 0.014, 0.040, Vector3(sx * (w / 2.0 - 0.20), -h / 2.0 - 0.012, -0.005), alu, 8, Vector3(PI / 2.0, 0, 0))

# 挂墙式铝合金框「门诊布局示意图」：真实宣传栏构造（背板/四边框/图纸/玻璃反光/挂装五金），
# 不再是层层叠放的薄方块。局部 +Z 朝观察者，-Z 贴墙。
static func lobby_map_board(parent: Node3D, pos: Vector3, w: float = 2.70, h: float = 1.40,
		rot_y: float = PI, title: String = "门诊布局示意图", zones: Array = []) -> Node3D:
	var g := Node3D.new()
	g.name = "map_board"
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var alu := m("map_alu", Color(0.60, 0.65, 0.63), 0.34, 0.70)
	var alu_dark := m("map_alu_dark", Color(0.26, 0.31, 0.30), 0.48, 0.50)
	var paper := m("map_paper_v2", Color(0.86, 0.84, 0.73), 0.94)
	# 贴墙背板 + 4 条独立铝合金边框（圆角实体，凸出于画面）
	box(g, Vector3(w, h, 0.030), Vector3(0, 0, -0.045), alu_dark)
	var fw := 0.055
	box(g, Vector3(w, fw, 0.075), Vector3(0, h / 2.0 - fw / 2.0, 0), alu)
	box(g, Vector3(w, fw, 0.075), Vector3(0, -h / 2.0 + fw / 2.0, 0), alu)
	box(g, Vector3(fw, h - 2.0 * fw, 0.075), Vector3(-w / 2.0 + fw / 2.0, 0, 0), alu)
	box(g, Vector3(fw, h - 2.0 * fw, 0.075), Vector3(w / 2.0 - fw / 2.0, 0, 0), alu)
	# 内嵌泛黄图纸
	box(g, Vector3(w - 0.10, h - 0.10, 0.012), Vector3(0, 0, -0.008), paper)
	# 四角角码螺钉
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			sph(g, 0.018, Vector3(sx * (w / 2.0 - fw / 2.0), sy * (h / 2.0 - fw / 2.0), 0.042), alu_dark)
	# 顶部金属铭牌
	box(g, Vector3(w - 0.24, 0.155, 0.024), Vector3(0, h / 2.0 - 0.155, 0.014), alu_dark)
	label3d(g, title, Vector3(0, h / 2.0 - 0.155, 0.030), 0.0, 0.105, Color(0.90, 0.93, 0.86))
	# 科室导向色块（圆角条 + 中文）
	for z: Array in zones:
		box(g, Vector3(0.72, 0.30, 0.012), Vector3(float(z[1]), float(z[2]), 0.008),
			m("map_zone_" + str(z[0]), z[3], 0.85))
		label3d(g, str(z[0]), Vector3(float(z[1]), float(z[2]), 0.020), 0.0, 0.062, Color(0.96, 0.95, 0.88))
	# 图纸分隔线与落款
	box(g, Vector3(w - 0.34, 0.010, 0.006), Vector3(0, -0.46, 0.012), alu_dark)
	label3d(g, "一楼 · 门诊楼", Vector3(0, -0.55, 0.016), 0.0, 0.068, Color(0.16, 0.26, 0.23))
	# 挂装五金：顶部两枚挂环 + 底部两枚托脚
	for sx in [-1.0, 1.0]:
		torus(g, 0.045, 0.010, Vector3(sx * (w / 2.0 - 0.30), h / 2.0 + 0.035, -0.020), alu, Vector3(PI / 2.0, 0, 0))
		cyl(g, 0.020, 0.055, Vector3(sx * (w / 2.0 - 0.30), -h / 2.0 - 0.020, -0.010), alu, 8, Vector3(PI / 2.0, 0, 0))
	return g

# 布质卷轴横幅：上下卷轴圆杆 + 连续布面 + 竖向褶皱 + 下摆垂坠 + 墙面挂钩（不再是硬板）
static func cloth_banner(parent: Node3D, pos: Vector3, w: float = 4.60, h: float = 0.44,
		rot_y: float = PI, text: String = "文明行医   患者至上") -> Node3D:
	var g := Node3D.new()
	g.name = "cloth_banner"
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var cloth := m("banner_cloth", Color(0.52, 0.10, 0.08), 0.96)
	var fold := m("banner_fold", Color(0.44, 0.075, 0.06), 0.98)
	var rod := m("banner_rod", Color(0.42, 0.36, 0.26), 0.55, 0.35)
	var hook := m("banner_hook", Color(0.55, 0.58, 0.55), 0.42, 0.65)
	# 连续布面（贴墙）
	box(g, Vector3(w, h, 0.016), Vector3(0, 0, -0.030), cloth)
	# 14 条竖向细褶皱：毫米级深度差，只提供明暗起伏
	var folds := 14
	var fw := (w - 0.10) / float(folds)
	for i in folds:
		var fx := -(w - 0.10) / 2.0 + (float(i) + 0.5) * fw
		var bulge := 0.006 + 0.004 * sin(float(i) * 1.7)
		box(g, Vector3(fw * 0.62, h - 0.06, 0.010), Vector3(fx, 0, -0.020 + bulge), fold)
	# 上下卷轴圆杆与端头木塞
	for sy in [-1.0, 1.0]:
		cyl(g, 0.026, w + 0.10, Vector3(0, sy * (h / 2.0 + 0.012), -0.010), rod, 10, Vector3(0, 0, PI / 2.0))
		for sx in [-1.0, 1.0]:
			sph(g, 0.032, Vector3(sx * (w / 2.0 + 0.05), sy * (h / 2.0 + 0.012), -0.010), rod)
	# 下摆垂坠边
	box(g, Vector3(w - 0.04, 0.045, 0.020), Vector3(0, -h / 2.0 - 0.012, -0.026), cloth)
	# 两端墙面挂钩（短，不会沿视线投影成贯穿画面的长线）
	for sx in [-1.0, 1.0]:
		torus(g, 0.038, 0.009, Vector3(sx * (w / 2.0 - 0.05), h / 2.0 + 0.075, -0.045), hook, Vector3(PI / 2.0, 0, 0))
		cyl(g, 0.008, 0.10, Vector3(sx * (w / 2.0 - 0.05), h / 2.0 + 0.035, -0.012), hook, 6)
	label3d(g, text, Vector3(0, 0, 0.010), 0.0, 0.17, Color(0.96, 0.92, 0.80))
	return g

# 真实 CC0 钢架药品柜（Poly Haven 1K PBR），外形尺寸对齐原程序化药柜
static func medicine_cabinet(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	load("res://scripts/ward_art.gd").supply_rack(parent,pos,rot_y)

# 真实 CC0 工具/治疗推车（Poly Haven 1K PBR）
static func treatment_cart(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	Models.instance("tool_cart", parent, pos, rot_y, 0.88, 0.62, 0.44)

# 壁挂配电箱 / 消防栓箱（贴墙）
static func utility_box(parent: Node3D, pos: Vector3, rot_y: float = 0.0, fire: bool = false) -> void:
	var g := Node3D.new()
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var col := Color(0.62, 0.14, 0.11) if fire else Color(0.50, 0.54, 0.51)
	var body := m("util_fire" if fire else "util_elec", col, 0.55, 0.35)
	box(g, Vector3(0.54, 0.66, 0.16), Vector3(0, 0, 0), body)
	box(g, Vector3(0.48, 0.60, 0.02), Vector3(0, 0, 0.085),
		m("util_door", col.lightened(0.12), 0.45, 0.35))
	box(g, Vector3(0.04, 0.12, 0.025), Vector3(0.18, 0, 0.10),
		m("util_handle", Color(0.72, 0.74, 0.70), 0.35, 0.7))
	if fire:
		label3d(g, "消火栓", Vector3(0, 0.16, 0.10), 0.0, 0.075, Color(0.96, 0.94, 0.88))
	else:
		label3d(g, "配电箱", Vector3(0, 0.16, 0.10), 0.0, 0.075, Color(0.12, 0.12, 0.12))

static func shelf_unit(parent: Node3D, pos: Vector3, w: float = 1.4, h: float = 1.9, rot_y: float = 0.0) -> void:
	Models.instance("bookshelf", parent, pos, rot_y, h, w)

static func monitor(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var metal := m("metal", Color(0.22, 0.24, 0.23), 0.5, 0.6)
	box(g, Vector3(0.56, 0.42, 0.06), Vector3(0, 0.28, 0), metal)
	box(g, Vector3(0.50, 0.36, 0.02), Vector3(0, 0.28, 0.035),
		m("screen", Color(0.06, 0.14, 0.12), 0.2, 0.2, null, Color(0.12, 0.35, 0.28), 0.55))
	var phosphor:=Color("83cfa2")
	label3d(g,"市二院  /  值班系统",Vector3(0,0.382,0.048),0,0.037,phosphor)
	label3d(g,"1993-07-14   03:00",Vector3(0,0.288,0.048),0,0.027,phosphor)
	label3d(g,"信号中断",Vector3(0,0.19,0.048),0,0.036,phosphor)
	box(g, Vector3(0.14, 0.06, 0.14), Vector3(0, 0.02, 0), metal)

static func sprinkler(parent: Node3D, pos: Vector3) -> void:
	var metal := m("metal", Color(0.44, 0.46, 0.45), 0.4, 0.75)
	cyl(parent, 0.02, 0.10, pos, metal, 8)
	cyl(parent, 0.045, 0.02, pos + Vector3(0, -0.06, 0), metal, 10)

static func smoke_detector(parent: Node3D, pos: Vector3) -> void:
	Models.instance("fire_alarm", parent, pos, 0.0, 0.16)

static func exit_sign(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos; g.rotation.y = rot_y
	parent.add_child(g)
	var box_m := m("green", Color(0.08, 0.34, 0.20), 0.4, 0.1, null, Color(0.15, 0.75, 0.40), 0.9)
	box(g, Vector3(0.62, 0.22, 0.06), Vector3.ZERO, box_m)
	box(g, Vector3(0.34, 0.06, 0.07), Vector3(0, 0, 0.005), m("white", Color(0.90, 0.96, 0.90), 0.3, 0.0, null, Color(0.7, 1.0, 0.8), 0.6))

static func wall_clock(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	Models.instance("clock", parent, pos, rot_y, 0.34)

# ===== 医院建筑结构件（与墙体有意结合，审计中标记为 struct_ 豁免穿墙） =====

# 门洞过梁 + 门套线：把 3.5m 全高开口收成 2.25m 真实门洞
static func doorway_header(parent: Node3D, pos: Vector3, width: float = CELL, axis: String = "h", transom: bool = true) -> void:
	var g := Node3D.new()
	g.position = pos
	g.name = "struct_doorway_header"
	parent.add_child(g)
	var frame := P.get_mat("painted_metal",Vector2(1.7,1),Color("847662"))
	var header := m("header_plaster", Color(0.82, 0.83, 0.78), 0.92)
	var glass := m("transom_glass", Color(0.30, 0.38, 0.37), 0.20, 0.15)
	var h_open := 2.25
	var top_h := 3.5 - h_open
	if axis == "h":
		box(g, Vector3(width, top_h, 0.26), Vector3(0, h_open + top_h / 2.0, 0), header).name = "struct_header"
		box(g, Vector3(width + 0.04, 0.10, 0.30), Vector3(0, h_open, 0), frame).name = "struct_lintel"
		for sx in [-1, 1]:
			box(g, Vector3(0.10, h_open, 0.30), Vector3(sx * (width / 2.0 - 0.05), h_open / 2.0, 0), frame).name = "struct_jamb"
		if transom:
			box(g, Vector3(width - 0.24, 0.34, 0.025), Vector3(0, h_open + 0.36, 0.14), glass).name = "struct_transom"
	else:
		box(g, Vector3(0.26, top_h, width), Vector3(0, h_open + top_h / 2.0, 0), header).name = "struct_header"
		box(g, Vector3(0.30, 0.10, width + 0.04), Vector3(0, h_open, 0), frame).name = "struct_lintel"
		for sz in [-1, 1]:
			box(g, Vector3(0.30, h_open, 0.10), Vector3(0, h_open / 2.0, sz * (width / 2.0 - 0.05)), frame).name = "struct_jamb"
		if transom:
			box(g, Vector3(0.025, 0.34, width - 0.24), Vector3(0.14, h_open + 0.36, 0), glass).name = "struct_transom"

# 带真实窗洞的墙格模块（替换实心墙格），含窗台、铁窗框、玻璃、窗栅
static func window_unit(parent: Node3D, pos: Vector3, axis: String = "h", sill: float = 1.05, h: float = 1.20) -> void:
	var g := Node3D.new()
	g.position = pos
	g.name = "struct_window_unit"
	parent.add_child(g)
	var wall_m := P.get_mat("plaster", Vector2(1.6, 1.8), Color(0.52, 0.56, 0.52))
	var tile_m := ShaderMaterial.new()
	tile_m.shader=preload("res://scripts/vitreous.gdshader")
	var iron := m("window_iron", Color(0.20, 0.23, 0.22), 0.55, 0.65)
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://scripts/night_glass.gdshader")
	var stone := m("windowsill", Color(0.58, 0.59, 0.54), 0.65)
	var top := sill + h
	var w := CELL
	# 窗扇靠室内墙皮安装，避免形成 1.6 米深的黑洞。
	var offset := 1.43 * (-signf(pos.z) if axis=="h" else -signf(pos.x))
	if axis == "h":
		box(g, Vector3(w, sill, CELL), Vector3(0, sill / 2.0, 0), wall_m).name = "struct_win_lower"
		box(g, Vector3(w, 3.5 - top, CELL), Vector3(0, (3.5 + top) / 2.0, 0), wall_m).name = "struct_win_upper"
		for side in [-1, 1]:
			box(g, Vector3(0.32, h, CELL), Vector3(side * (w / 2.0 - 0.16), sill + h / 2.0, 0), wall_m).name = "struct_win_pier"
		box(g, Vector3(w - 0.60, 0.06, CELL + 0.16), Vector3(0, sill + 0.03, 0), stone).name = "struct_win_sill"
		box(g, Vector3(w - 0.62, h - 0.06, 0.04), Vector3(0, sill + h / 2.0, offset), glass).name = "struct_win_glass"
		for sx in [-1, 0, 1]:
			box(g, Vector3(0.05, h - 0.04, 0.08), Vector3(sx * (w / 2.0 - 0.34), sill + h / 2.0, offset), iron).name = "struct_win_bar"
		for sy in [-0.28, 0.28]:
			box(g, Vector3(w - 0.62, 0.04, 0.08), Vector3(0, sill + h / 2.0 + sy, offset), iron).name = "struct_win_bar"
		for side in [-1, 1]:
			box(g, Vector3(w - 0.60, 1.02, 0.022), Vector3(0, 0.51, side * (CELL / 2.0 + 0.012)), tile_m).name = "struct_win_tile"
	else:
		box(g, Vector3(CELL, sill, w), Vector3(0, sill / 2.0, 0), wall_m).name = "struct_win_lower"
		box(g, Vector3(CELL, 3.5 - top, w), Vector3(0, (3.5 + top) / 2.0, 0), wall_m).name = "struct_win_upper"
		for side in [-1, 1]:
			box(g, Vector3(CELL, h, 0.32), Vector3(0, sill + h / 2.0, side * (w / 2.0 - 0.16)), wall_m).name = "struct_win_pier"
		box(g, Vector3(CELL + 0.16, 0.06, w - 0.60), Vector3(0, sill + 0.03, 0), stone).name = "struct_win_sill"
		box(g, Vector3(0.04, h - 0.06, w - 0.62), Vector3(offset, sill + h / 2.0, 0), glass).name = "struct_win_glass"
		for sz in [-1, 0, 1]:
			box(g, Vector3(0.08, h - 0.04, 0.05), Vector3(offset, sill + h / 2.0, sz * (w / 2.0 - 0.34)), iron).name = "struct_win_bar"
		for sy in [-0.28, 0.28]:
			box(g, Vector3(0.08, 0.04, w - 0.62), Vector3(offset, sill + h / 2.0 + sy, 0), iron).name = "struct_win_bar"
		for side in [-1, 1]:
			box(g, Vector3(0.022, 1.02, w - 0.60), Vector3(side * (CELL / 2.0 + 0.012), 0.51, 0), tile_m).name = "struct_win_tile"

	# 在双面分区墙上补齐另一面的窗框，避免从病房内看见深槽。
	var facing:=Vector3.BACK if axis=="h" else Vector3.RIGHT
	var interior:=axis=="v" and absf(pos.x)<20
	for mi in g.get_children():
		if not mi is MeshInstance3D:continue
		if mi.material_override==glass:mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if interior and (mi.material_override==glass or mi.material_override==iron):
			var other:=mi.duplicate() as MeshInstance3D
			other.position-=facing*2.0*offset
			g.add_child(other)
	# 天井冷光从窗格外投向地面，由真实窗棂和家具遮挡。
	var dir:=facing*signf(offset)
	if interior and pos.x>0.0 and pos.z>-3.2:dir=-dir
	var src:=dir*0.32+Vector3.UP*2.09
	var l:=spot(g,src,src+dir*4.4+Vector3.DOWN*1.72+Vector3.UP.cross(dir)*0.88,Color("79b6d8"),2.85,45,7.8)
	l.shadow_enabled=true
	l.shadow_normal_bias=0.19
	l.light_size=0.064
	l.light_volumetric_fog_energy=0.7
	l.distance_fade_enabled=true
	l.distance_fade_begin=13.0
	l.distance_fade_shadow=11.0
	l.distance_fade_length=4.0


# 医院走廊墙面：瓷砖墙裙 + 压顶 + 不锈钢防撞扶手（带支架）+ 踢脚线
static func hospital_wall_finish(parent: Node3D, pos: Vector3, length: float, axis: String, tile_mat: Material, rail_mat: Material, trim_mat: Material, flip: bool = false) -> void:
	var g := Node3D.new()
	g.position = pos
	if flip:
		g.rotation.y = PI
	g.name = "struct_wall_finish"
	parent.add_child(g)
	# 墙裙瓷砖按真实米数平铺（每段墙独立 UV 缩放，避免长墙瓷砖被拉伸糊成马赛克）
	var tile_m: Material = tile_mat
	if tile_mat is StandardMaterial3D and tile_mat.has_meta("meters"):
		var period: float = float(tile_mat.get_meta("meters"))
		var tm2 := tile_mat.duplicate() as StandardMaterial3D
		tm2.uv1_scale = Vector3(length / period, 1.18 / period, 1.0)
		tile_m = tm2
	if axis == "h":
		box(g, Vector3(length, 1.18, 0.025), Vector3(0, 0.59, 0), tile_m).name = "struct_wall_tile"
		box(g, Vector3(length, 0.035, 0.045), Vector3(0, 1.19, 0), trim_mat).name = "struct_tile_cap"
		box(g, Vector3(length, 0.10, 0.035), Vector3(0, 0.05, 0), trim_mat).name = "struct_skirt"
		box(g, Vector3(length, 0.065, 0.055), Vector3(0, 0.92, 0.045), rail_mat).name = "struct_handrail"
		var n := int(length / 1.6)
		for i in range(n + 1):
			var x := -length / 2.0 + float(i) * (length / maxf(1.0, float(n)))
			box(g, Vector3(0.04, 0.07, 0.06), Vector3(x, 0.90, 0.018), rail_mat).name = "struct_rail_bracket"
	else:
		box(g, Vector3(0.025, 1.18, length), Vector3(0, 0.59, 0), tile_m).name = "struct_wall_tile"
		box(g, Vector3(0.045, 0.035, length), Vector3(0, 1.19, 0), trim_mat).name = "struct_tile_cap"
		box(g, Vector3(0.035, 0.10, length), Vector3(0, 0.05, 0), trim_mat).name = "struct_skirt"
		box(g, Vector3(0.055, 0.065, length), Vector3(0.045, 0.92, 0), rail_mat).name = "struct_handrail"
		var n := int(length / 1.6)
		for i in range(n + 1):
			var z := -length / 2.0 + float(i) * (length / maxf(1.0, float(n)))
			box(g, Vector3(0.06, 0.07, 0.04), Vector3(0.018, 0.90, z), rail_mat).name = "struct_rail_bracket"

# ===== 年久失修：破损几何与满墙告示 =====
# 所有节点名含 struct_，不参与壁挂审计（check_all_mounts）与家具碰撞扫描
# （_scan_furniture），因此不会新增跨门洞误报或改变玩家可达性。
# 用基于坐标的确定性哈希代替 randf()，保证每次运行布局一致、审计可复现。
static func _wr(s:int)->float:
	var x:=sin(float(s)*12.9898)*43758.5453
	return x-floor(x)

# 在局部 XY 平面生成一块不规则多边形薄片（法线 +Z），用于墙皮剥落。
static func _wear_patch(parent:Node3D, pos:Vector3, rx:float, ry:float, col:Color, seed:int, depth:float)->MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts:Array[Vector3]=[]
	var n:=7
	for i in n:
		var a:=float(i)*TAU/float(n)
		var k:=0.70+0.58*_wr(seed+i*11)
		pts.append(Vector3(cos(a)*rx*k,sin(a)*ry*k,depth))
	for i in range(1,n-1):
		st.add_vertex(pts[0]); st.add_vertex(pts[i]); st.add_vertex(pts[i+1])
	st.generate_normals()
	var mi:=MeshInstance3D.new()
	mi.name="struct_wear_patch"
	mi.mesh=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=col
	mat.roughness=0.96
	mi.material_override=mat
	mi.position=pos
	parent.add_child(mi)
	return mi

# 上半墙墙皮剥落：露出底层砂浆 + 边缘翘起的旧漆皮（两层带前后深度）。
static func wall_peel(parent:Node3D, pos:Vector3, length:float, axis:String, seed:int=1)->void:
	var g:=Node3D.new()
	g.name="struct_wear_wall_peel_%d"%seed
	g.position=pos
	if axis=="v": g.rotation.y=PI/2.0
	parent.add_child(g)
	var count:=maxi(1,int(length/1.4))
	for i in range(count):
		var s:=seed*131+i*17
		var x:=-length/2.0+(float(i)+0.5)*length/float(count)+(_wr(s)-0.5)*0.24
		var y:=1.38+_wr(s+3)*1.28
		var rx:=0.20+_wr(s+5)*0.32
		var ry:=0.15+_wr(s+9)*0.28
		_wear_patch(g,Vector3(x,y,0),rx,ry,Color(0.29,0.28,0.24),s,0.008)
		var lip:=_wear_patch(g,Vector3(x+rx*0.52,y+ry*0.32,0),rx*0.44,ry*0.42,Color(0.55,0.60,0.53),s+77,0.022)
		lip.rotation.x=-0.16-_wr(s+13)*0.20

# 吊顶缺板：深色凹洞 + T 型龙骨 + 一条垂落线缆。
static func ceiling_gap(parent:Node3D, pos:Vector3, seed:int=1)->void:
	var g:=Node3D.new()
	g.name="struct_wear_ceiling_gap_%d"%int(absf(pos.x)*10.0+absf(pos.z)*10.0)
	g.position=pos
	parent.add_child(g)
	var dark:=m("sw_dark",Color(0.10,0.12,0.11),0.98)
	box(g,Vector3(0.55,0.012,0.55),Vector3(0,0,0),dark).name="struct_gap_hole"
	var alu:=m("sw_alu",Color(0.42,0.45,0.43),0.60,0.35)
	box(g,Vector3(0.60,0.026,0.020),Vector3(0,0.016,0),alu).name="struct_gap_rail"
	box(g,Vector3(0.020,0.026,0.60),Vector3(0,0.016,0),alu).name="struct_gap_rail"
	var wire:=m("sw_wire",Color(0.15,0.14,0.13),0.90)
	var w:=tube(g,0.004,Vector3(0.10,0.0,0.05),Vector3(0.14,-0.40-0.22*_wr(seed),0.09),wire,6)
	w.name="struct_gap_wire"

# 满墙泛黄告示 / 黄符：参考全景里"贴满纸"的密度，而非只有规整公告栏。
static func notice_wall(parent:Node3D, pos:Vector3, length:float, axis:String, seed:int=1)->void:
	var g:=Node3D.new()
	g.name="struct_wear_notice_wall_%d"%seed
	g.position=pos
	if axis=="v": g.rotation.y=PI/2.0
	parent.add_child(g)
	var paper:=m("sw_paper",Color(0.86,0.81,0.66),0.95,0.0,TextureGen.chart_tex())
	var tal:=m("sw_tal",Color(0.88,0.79,0.53),0.95,0.0,TextureGen.talisman_tex())
	var red:=m("sw_red",Color(0.52,0.14,0.12),0.92)
	var count:=maxi(1,int(length/0.80))
	for i in range(count):
		var s:=seed*197+i*29
		var x:=-length/2.0+(float(i)+0.5)*length/float(count)+(_wr(s)-0.5)*0.09
		var y:=1.40+_wr(s+4)*1.42
		var w:=0.15+_wr(s+7)*0.12
		var h:=0.20+_wr(s+11)*0.15
		var mat:=paper if _wr(s+15)>0.34 else tal
		var p:=box(g,Vector3(w,h,0.006),Vector3(x,y,0.010),mat)
		p.name="struct_notice"
		p.rotation.z=(_wr(s+19)-0.5)*0.15
		if _wr(s+23)>0.60:
			box(g,Vector3(w*0.62,0.012,0.008),Vector3(x,y+h*0.32,0.016),red).name="struct_notice_mark"

# 惊吓体：白衣护士 / 寿衣人（精细人形，替代圆柱+球）
static func scare_figure(parent: Node3D, pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	if USE_AI_SHROUD and ResourceLoader.exists("res://assets/models/ai/shroud_figure.glb"):
		Models.instance("ai_shroud", g, Vector3.ZERO, 0.0, 1.78)
		return g
	var cloth := m("nurse_cloth", Color(0.80, 0.83, 0.80), 0.96)
	var cloth_dark := m("nurse_shadow", Color(0.62, 0.66, 0.63), 0.96)
	var skin := m("pale_skin", Color(0.76, 0.72, 0.66), 0.88)
	var hair := m("long_hair", Color(0.03, 0.03, 0.03), 0.98)
	var red := m("nurse_badge", Color(0.56, 0.10, 0.08), 0.85)
	var eye := m("sunken_eye", Color(0.02, 0.02, 0.02), 0.9)
	# 双腿与黑鞋
	for sx in [-0.11, 0.11]:
		box(g, Vector3(0.13, 0.76, 0.15), Vector3(sx, 0.38, 0), cloth_dark)
		box(g, Vector3(0.14, 0.08, 0.24), Vector3(sx, 0.04, 0.04), hair)
	# 白大褂下摆与躯干（略呈锥形）
	box(g, Vector3(0.46, 0.62, 0.26), Vector3(0, 0.90, 0), cloth)
	box(g, Vector3(0.42, 0.42, 0.24), Vector3(0, 1.42, 0), cloth)
	# 领口与红胸牌
	box(g, Vector3(0.20, 0.12, 0.02), Vector3(0, 1.56, 0.125), skin)
	box(g, Vector3(0.08, 0.05, 0.02), Vector3(0.12, 1.44, 0.125), red)
	# 双臂自然下垂（袖口）
	for sx in [-1, 1]:
		box(g, Vector3(0.14, 0.58, 0.15), Vector3(sx * 0.28, 1.24, 0), cloth, Vector3(0, 0, sx * 0.06))
		sph(g, 0.06, Vector3(sx * 0.31, 0.94, 0.02), skin)
	# 颈部与苍白的脸
	cyl(g, 0.06, 0.11, Vector3(0, 1.68, 0), skin, 8)
	sph(g, 0.135, Vector3(0, 1.83, 0.01), skin, Vector3(0.88, 1.10, 0.80))
	# 披散黑发（遮住半张脸）
	sph(g, 0.145, Vector3(0, 1.87, -0.03), hair, Vector3(0.96, 0.92, 0.85))
	box(g, Vector3(0.26, 0.42, 0.08), Vector3(0, 1.62, -0.10), hair)
	for sx in [-1, 1]:
		box(g, Vector3(0.06, 0.34, 0.07), Vector3(sx * 0.13, 1.66, 0.045), hair)
	# 凹陷黑眼窝
	for sx in [-1, 1]:
		sph(g, 0.026, Vector3(sx * 0.048, 1.84, 0.108), eye, Vector3(1.0, 0.8, 0.5))
	# 护士帽 + 红十字
	box(g, Vector3(0.30, 0.12, 0.22), Vector3(0, 2.00, -0.01), cloth)
	box(g, Vector3(0.05, 0.02, 0.005), Vector3(0, 2.01, 0.105), red)
	box(g, Vector3(0.02, 0.06, 0.005), Vector3(0, 2.01, 0.105), red)
	return g

static func door_frame(parent: Node3D, pos: Vector3, width: float, axis: String, label_tex: Texture) -> MeshInstance3D:
	var g := Node3D.new()
	g.position = pos
	parent.add_child(g)
	var frame := m("doorframe", Color(0.14, 0.17, 0.16), 0.8, 0.2)
	# 两个朝向都使用同一局部坐标系，门把手和铆钉随门页隐藏。
	if axis=="v":g.rotation.y=PI/2
	var metal:=m("gate_metal",Color("76817d"),0.41,0.57)
	var leaf_mat:=m("gate_paint",Color("394c48"),0.57,0.22)
	var glass:=m("peephole",Color("102c32"),0.16,0.21)
	box(g,Vector3(width+0.32,0.79,0.26),Vector3(0,3.105,0),frame)
	for side in [-1,1]:
		var jamb:=box(g,Vector3(0.24,2.71,0.24),Vector3(side*(width/2+0.04),1.355,0),frame)
		jamb.name="struct_jamb"
	var leaf:=box(g,Vector3(width-0.16,2.71,0.09),Vector3(0,1.355,0),leaf_mat)
	for side in [-1,1]:
		var z:float=side*0.05
		box(leaf,Vector3(0.019,2.7,0.013),Vector3(0,0,z),frame)
		for sx in [-1,1]:
			var x:float=sx*width*0.235
			box(leaf,Vector3(0.78,0.44,0.034),Vector3(x,0.47,z),metal)
			box(leaf,Vector3(0.71,0.37,0.036),Vector3(x,0.47,z*1.13),glass)
			for i in 4:
				box(leaf,Vector3(0.016,0.386,0.018),Vector3(x-0.24+i*0.16,0.47,z*1.55),metal)
			for y in [-1.1,-0.62,0.13]:
				box(leaf,Vector3(1.23,0.037,0.021),Vector3(x,y,z),metal)
			for y in [-0.35,0.01]:
				tube(leaf,0.016,Vector3(sx*0.138,y,z),Vector3(sx*0.138,y,z*3.4),metal,12)
			tube(leaf,0.021,Vector3(sx*0.138,-0.361,z*3.4),Vector3(sx*0.138,0.021,z*3.4),metal,16)
	var plaque:=MeshInstance3D.new()
	var face:=QuadMesh.new()
	face.size=Vector2(1.26,0.39)
	plaque.mesh=face
	var print_mat:=StandardMaterial3D.new()
	print_mat.albedo_texture=label_tex
	print_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	plaque.material_override=print_mat
	plaque.position=Vector3(0,1.01,-0.076)
	plaque.rotation.y=PI
	leaf.add_child(plaque)
	return leaf

# ===== 手机端静态合批（opt_full_mobile） =====
# 把可安全烘焙的静态 MeshInstance3D 按「材质 + 6.4m 空间块」用 SurfaceTool 合并。
# 只合并 material_override 非空、单 surface、无子节点、未被排除的动态节点。
# 交互物、门页、纸人、灯笼、抽屉、电梯门、护士、担架、贴花等必须放进 excluded_roots。
static func _mark_excluded(n:Node, ids:Dictionary)->void:
	if n is MeshInstance3D:
		ids[n.get_instance_id()]=true
	for c in n.get_children():
		_mark_excluded(c,ids)

static func merge_static(room:Node3D, excluded_roots:Array, chunk:float=6.4)->int:
	var excluded:Dictionary={}
	for root in excluded_roots:
		if root != null and is_instance_valid(root) and root is Node:
			_mark_excluded(root,excluded)
	var inv:Transform3D=room.global_transform.affine_inverse()
	var buckets:Dictionary={}
	for n in room.find_children("*","MeshInstance3D",true,false):
		var mi:=n as MeshInstance3D
		if mi==null or excluded.has(mi.get_instance_id()):continue
		if mi.mesh==null or mi.material_override==null:continue
		if mi.get_child_count()>0:continue
		if mi.mesh.get_surface_count()!=1:continue
		if mi.has_meta("no_merge") or mi.visibility_range_end>0.0:continue
		if not mi.visible:continue
		var xf:Transform3D=inv * mi.global_transform
		if xf.basis.determinant()<0.000001:continue
		var ctr:=xf.origin
		var key:=str(mi.material_override.get_instance_id())+"|"+str(int(floor(ctr.x/chunk)))+"|"+str(int(floor(ctr.z/chunk)))
		if not buckets.has(key):
			buckets[key]={"mat":mi.material_override,"items":[]}
		buckets[key]["items"].append({"mi":mi,"xf":xf})
	var merged_nodes:=0
	var removed:=0
	var before:=room.find_children("*","MeshInstance3D",true,false).size()
	for key in buckets:
		var b:Dictionary=buckets[key]
		var items:Array=b["items"]
		if items.size()<2:continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in items:
			var m:MeshInstance3D=it["mi"]
			st.append_from(m.mesh,0,it["xf"])
		var am:ArrayMesh=st.commit()
		if am==null or am.get_surface_count()==0:continue
		for it in items:
			var m:MeshInstance3D=it["mi"]
			if is_instance_valid(m):
				var par:=m.get_parent()
				if par!=null:par.remove_child(m)
				m.queue_free()
				removed+=1
		var out:=MeshInstance3D.new()
		out.name="merged_static_%d"%merged_nodes
		out.mesh=am
		out.material_override=b["mat"]
		out.set_meta("merged_static",true)
		room.add_child(out)
		merged_nodes+=1
	print("[MERGE] chapter static batched: before=%d removed=%d merged_chunks=%d after=%d" % [
		before,removed,merged_nodes,room.find_children("*","MeshInstance3D",true,false).size()])
	return merged_nodes
