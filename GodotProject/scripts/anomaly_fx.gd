extends RefCounted

# 1.14 查房异常（Anomaly / 不对劲）：随线索进度悄悄出现在场景里的异常物件。
# 参考公开玩法 RobotAnomaly 的“找出不对劲”，不搬任何素材：
# 位置在章节构建时以隐形节点摆好，激活后只是把节点显示出来；
# 玩家走近、准星对准它时提示“上报异常”，上报成功灯管轻闪 + 记入档案。
# 只负责摆放/显隐/判定/状态存取，不参与碰撞与寻路。

const B = preload("res://scripts/builder.gd")

var host: Node3D
var root: Node3D
var audio
var specs: Array = []
var active: Dictionary = {}
var reported: Dictionary = {}
var clock := 0.0

func setup(host_node: Node3D, room: Node3D, a, defs: Array) -> void:
	host = host_node
	audio = a
	root = Node3D.new()
	root.name = "anomalies"
	room.add_child(root)
	for d in defs:
		var dd: Dictionary = d
		var p: Vector3 = dd["pos"]
		var node := _art(str(dd["kind"]), root, p, float(dd.get("yaw", 0.0)))
		node.name = "anom_" + str(dd["id"])
		node.visible = false
		var lights: Array = []
		for l in node.find_children("*", "Light3D", true, false):
			var ol := l as OmniLight3D
			lights.append({"node": ol, "base": ol.light_energy, "phase": float(specs.size()) * 1.3})
		specs.append({
			"id": str(dd["id"]), "node": node,
			"pos": p + Vector3(0.0, float(dd.get("focus_y", 0.16)), 0.0),
			"hint": str(dd.get("hint", "这不对劲 · 上报异常")),
			"name": str(dd.get("name", "异常")),
			"note": str(dd.get("note", "")),
			"lights": lights
		})

func _art(kind: String, parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	var black := B.m("anom_black", Color("141514"), 0.92, 0.0)
	var sole := B.m("anom_sole", Color("cfc9b6"), 0.9, 0.0)
	var white := B.m("anom_white", Color("ddd7c4"), 0.92, 0.0)
	var pale := B.m("anom_pale", Color("e8e2cf"), 0.88, 0.0)
	var brass := B.m("anom_brass", Color("9c7a3e"), 0.42, 0.62)
	var wax := B.m("anom_wax", Color("efe6cf"), 0.72, 0.0, null, Color("ffb060"), 0.55)
	var flame := B.m("anom_flame", Color("ffcf7a"), 0.5, 0.0, null, Color("ffb454"), 2.4)
	var ash := B.m("anom_ash", Color("6e6a60"), 0.96, 0.0)
	var red := B.m("anom_red", Color("7c1f18"), 0.8, 0.0)
	var dark := B.m("anom_dark", Color("2a2620"), 0.9, 0.0)
	var stick := B.m("anom_stick", Color("6b3f22"), 0.8, 0.0)
	var glow := B.m("anom_paper_glow", Color("efe6cf"), 0.82, 0.0, null, Color("ffcf8f"), 0.85)
	match kind:
		"shoes":
			# 一双黑布鞋：并排摆在路中央，鞋头朝 yaw 方向
			for side in [-1, 1]:
				var sx := float(side) * 0.105
				B.box(g, Vector3(0.126, 0.022, 0.265), Vector3(sx, 0.011, -0.02), sole)
				B.sph(g, 1.0, Vector3(sx, 0.044, -0.03), black, Vector3(0.062, 0.042, 0.132))
				B.torus(g, 0.045, 0.012, Vector3(sx, 0.070, 0.032), black, Vector3(PI / 2.0, 0.0, 0.0))
		"candles":
			# 三支白蜡烛 + 碗里的香灰
			for i in 3:
				var cx := float(i - 1) * 0.095
				var hh := 0.13 + 0.048 * i
				B.cyl(g, 0.021, hh, Vector3(cx, hh * 0.5, 0.0), wax, 14)
				B.sph(g, 1.0, Vector3(cx, hh + 0.022, 0.0), flame, Vector3(0.017, 0.032, 0.017))
			B.cyl(g, 0.086, 0.05, Vector3(0.0, 0.025, 0.17), white, 16)
			B.cyl(g, 0.070, 0.012, Vector3(0.0, 0.052, 0.17), ash, 16)
			var cl := B.light(g, Vector3(0.0, 0.30, 0.06), Color("ffb45e"), 0.42, 2.6)
			cl.shadow_enabled = false
		"cloth":
			# 从顶上垂下来的三条白布（晾在走廊里，不像医院该有的东西）
			B.cyl(g, 0.008, 1.24, Vector3(0.0, 2.88, 0.0), dark, 6)
			B.box(g, Vector3(1.05, 0.035, 0.035), Vector3(0.0, 2.26, 0.0), dark)
			for i in 3:
				var hh2: float = [0.70, 0.92, 0.60][i]
				var strip := B.box(g, Vector3(0.17, hh2, 0.012), Vector3(float(i - 1) * 0.30, 2.24 - hh2 * 0.5, 0.0), pale)
				strip.rotation.z = float(i - 1) * 0.05
		"mark":
			# 墙上多出来的“奠”字与一张压着的黄纸
			B.label3d(g, "奠", Vector3(0.0, 1.55, 0.0), 0.0, 0.52, Color(0.70, 0.13, 0.10))
			B.box(g, Vector3(0.36, 0.5, 0.012), Vector3(0.0, 1.05, -0.015), pale)
			B.box(g, Vector3(0.26, 0.36, 0.006), Vector3(0.0, 1.06, -0.024), B.m("anom_yellow", Color("d8c58c"), 0.94, 0.0))
		"bowl":
			# 地上的白瓷碗：碗里三炷香
			B.cyl(g, 0.112, 0.058, Vector3(0.0, 0.029, 0.0), white, 18)
			B.cyl(g, 0.118, 0.012, Vector3(0.0, 0.060, 0.0), pale, 18)
			B.cyl(g, 0.092, 0.008, Vector3(0.0, 0.067, 0.0), ash, 18)
			for i in 3:
				var ang := float(i - 1) * 0.17
				var st := B.cyl(g, 0.0045, 0.24, Vector3(float(i - 1) * 0.032, 0.185, 0.0), stick, 6)
				st.rotation.z = ang
				B.sph(g, 1.0, Vector3(float(i - 1) * 0.032 - sin(ang) * 0.12, 0.305, 0.0), flame, Vector3(0.012, 0.02, 0.012))
		"lantern":
			# 走廊顶上多出来的一盏白纸灯笼（发微光）
			B.cyl(g, 0.010, 0.98, Vector3(0.0, 3.01, 0.0), dark, 6)
			B.box(g, Vector3(0.22, 0.03, 0.22), Vector3(0.0, 2.52, 0.0), dark)
			B.cyl(g, 0.185, 0.30, Vector3(0.0, 2.34, 0.0), glow, 20)
			B.cyl(g, 0.145, 0.03, Vector3(0.0, 2.50, 0.0), brass, 20)
			B.cyl(g, 0.145, 0.03, Vector3(0.0, 2.18, 0.0), brass, 20)
			B.box(g, Vector3(0.026, 0.34, 0.026), Vector3(0.0, 1.99, 0.0), red)
			var ll := B.light(g, Vector3(0.0, 2.34, 0.0), Color("ffc47a"), 0.55, 3.6)
			ll.shadow_enabled = false
	return g

# 激活下一个还没出现过的异常，返回它的 id；没有可激活的返回空串。
func activate_next() -> String:
	for s in specs:
		var id := str(s["id"])
		if active.has(id) or reported.has(id):
			continue
		s["node"].visible = true
		active[id] = true
		return id
	return ""

func _activate_id(id: String) -> bool:
	for s in specs:
		if str(s["id"]) == id and not reported.has(id):
			s["node"].visible = true
			active[id] = true
			return true
	return false

func is_active(id: String) -> bool:
	return active.has(id)

# 准星是否对准某个已激活的异常；返回 {id,pos,hint} 或 {}。
func check(pos: Vector3, look: Vector3, eye_height: float) -> Dictionary:
	if active.is_empty():
		return {}
	var eye := pos + Vector3.UP * eye_height
	var dir := look.normalized()
	var best: Dictionary = {}
	var best_score := INF
	for s in specs:
		var id := str(s["id"])
		if not active.has(id):
			continue
		var p: Vector3 = s["pos"]
		var off: Vector3 = p - eye
		var dist := off.length()
		if dist > 3.1:
			continue
		var d := off.normalized().dot(dir)
		if d < 0.955 and dist > 0.6:
			continue
		var score := dist * 0.2 + (1.0 - d)
		if score >= best_score:
			continue
		if host != null and host.has_method("_clear_path") and not host._clear_path(eye, p, "anom"):
			continue
		best_score = score
		best = {"id": id, "pos": p, "hint": str(s["hint"])}
	return best

func report(id: String) -> Dictionary:
	if not active.has(id):
		return {}
	active.erase(id)
	reported[id] = true
	for s in specs:
		if str(s["id"]) == id:
			if s["node"] != null and is_instance_valid(s["node"]):
				s["node"].visible = false
			return {"id": id, "pos": s["pos"], "name": str(s["name"]), "note": str(s["note"])}
	return {}

func reset() -> void:
	active.clear()
	reported.clear()
	for s in specs:
		if s["node"] != null and is_instance_valid(s["node"]):
			s["node"].visible = false

func export_state() -> Dictionary:
	return {"active": active.keys(), "reported": reported.keys()}

func import_state(d: Dictionary) -> void:
	reset()
	var rp = d.get("reported", [])
	if rp is Array:
		for v in rp:
			reported[str(v)] = true
	var ac = d.get("active", [])
	if ac is Array:
		for v in ac:
			_activate_id(str(v))

func tick(delta: float) -> void:
	clock += delta
	for s in specs:
		if not active.has(str(s["id"])):
			continue
		for rec in s["lights"]:
			var l: OmniLight3D = rec["node"]
			if l != null and is_instance_valid(l):
				l.light_energy = float(rec["base"]) * (0.82 + 0.18 * sin(clock * 8.6 + float(rec["phase"])))
