extends RefCounted

# 1.12 环境恐怖事件（非贴脸）：远处站立人影、物件自行掉落、轮椅滑动。
# 由章节世界在两个进度节点调用，数量有限（每章 3~4 处），每个事件只触发一次。
# 只负责可见/可听的表现，不参与交互与碰撞判定。

const B = preload("res://scripts/builder.gd")
const Models = preload("res://scripts/models.gd")

var room: Node3D
var audio
var root: Node3D
var watchers: Array = []
var props: Array = []
var clock := 0.0

func setup(host: Node3D, a) -> void:
	room = host
	audio = a
	root = Node3D.new()
	root.name = "horror_fx"
	host.add_child(root)

func clear() -> void:
	for w in watchers:
		if w.node != null and is_instance_valid(w.node):
			w.node.queue_free()
	watchers.clear()
	for p in props:
		if p != null and is_instance_valid(p):
			p.queue_free()
	props.clear()

# 远处人影：站在 pos，面向玩家，ttl 秒后或被靠近到 4.4m 内时消失。
func watcher(pos: Vector3, yaw: float = 0.0, ttl: float = 9.0, rim: bool = true) -> Node3D:
	var fig := B.scare_figure(root, pos)
	fig.rotation.y = yaw
	fig.visible = true
	if rim:
		var glow := B.light(fig, Vector3(0, 1.75, 0.35), Color("9fc7cf"), 0.5, 2.4)
		glow.shadow_enabled = false
		glow.light_specular = 0.1
	watchers.append({"node": fig, "ttl": ttl, "phase": randf() * TAU})
	props.append(fig)
	return fig

# 物件掉落：从 pos 落到地面，落地时播放音效并轻弹一下，留在原地。
func drop(pos: Vector3, kind: String = "tray", sound: String = "extra_clatter", delay: float = 0.0) -> Node3D:
	var n := _prop(kind)
	n.position = pos
	n.rotation = Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.25, 0.25))
	root.add_child(n)
	props.append(n)
	var floor_y: float = 0.02 if kind != "papers" else 0.012
	var fall_t: float = 0.44 if kind != "papers" else 1.15
	var tw := n.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(n, "position:y", floor_y, fall_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(n, "rotation:x", randf_range(1.1, 1.6), fall_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(n, "rotation:z", randf_range(0.5, 1.4) * (1.0 if randf() < 0.5 else -1.0), fall_t)
	tw.tween_callback(func():
		if audio != null and sound != "":
			if sound.begins_with("extra_"):
				audio.at(sound, pos, 0.92)
			else:
				audio.at(sound, pos, 0.9)
	)
	if kind != "papers":
		tw.tween_property(n, "position:y", floor_y + 0.075, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position:y", floor_y, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			if audio != null and sound.begins_with("extra_"):
				audio.at(sound, pos, 0.34, 60)
		)
	return n

# 轮椅自行滑动：停在 pos 的轮椅朝 yaw 方向滑出 dist 米后停住。
func roll_wheelchair(pos: Vector3, yaw: float, dist: float = 1.3, delay: float = 0.0, dur: float = 2.2) -> Node3D:
	var n := Models.instance("wheelchair", root, pos, yaw, 0.95)
	props.append(n)
	var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var tw := n.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(n, "position", pos + dir * dist, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "rotation:y", yaw + 0.35, dur)
	tw.tween_callback(func():
		if audio != null:
			audio.at("extra_thud", pos + dir * dist, 0.42, 80)
	)
	return n

func _prop(kind: String) -> Node3D:
	var g := Node3D.new()
	var steel := B.m("fx_steel", Color("9aa39c"), 0.38, 0.62)
	var steel_dark := B.m("fx_steel_dark", Color("5a635f"), 0.46, 0.55)
	var enamel := B.m("fx_enamel", Color("d9d7c4"), 0.42, 0.08)
	var glass := B.m("fx_glass", Color(0.62, 0.74, 0.68, 0.62), 0.16, 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var paper := B.m("fx_paper", Color(0.86, 0.82, 0.70), 0.94, 0.02)
	match kind:
		"basin":
			B.cyl(g, 0.24, 0.055, Vector3(0, 0.03, 0), steel, 22)
			B.cyl(g, 0.20, 0.012, Vector3(0, 0.06, 0), steel_dark, 22)
		"bottle":
			B.cyl(g, 0.036, 0.17, Vector3(0, 0.085, 0), glass, 14)
			B.cyl(g, 0.02, 0.03, Vector3(0, 0.185, 0), enamel, 12)
			B.cyl(g, 0.024, 0.018, Vector3(0, 0.205, 0), steel, 12)
		"papers":
			for i in 4:
				B.box(g, Vector3(0.21, 0.004, 0.29), Vector3(randf_range(-0.06, 0.06), 0.01 + i * 0.006, randf_range(-0.05, 0.05)), paper, Vector3(0, randf_range(-0.5, 0.5), randf_range(-0.2, 0.2)))
		_:
			# 不锈钢治疗盘 + 里面滑出的镊子/小瓶
			B.box(g, Vector3(0.42, 0.014, 0.30), Vector3(0, 0.007, 0), steel)
			B.box(g, Vector3(0.38, 0.03, 0.012), Vector3(0, 0.016, 0.15), steel_dark)
			B.box(g, Vector3(0.38, 0.03, 0.012), Vector3(0, 0.016, -0.15), steel_dark)
			B.box(g, Vector3(0.012, 0.03, 0.30), Vector3(0.205, 0.016, 0), steel_dark)
			B.box(g, Vector3(0.012, 0.03, 0.30), Vector3(-0.205, 0.016, 0), steel_dark)
			B.cyl(g, 0.028, 0.15, Vector3(0.07, 0.02, 0.02), enamel, 12, Vector3(PI / 2, 0, 0.5))
			B.box(g, Vector3(0.015, 0.006, 0.17), Vector3(-0.07, 0.02, -0.02), steel_dark, Vector3(0, 0.4, 0))
	return g

# 每帧驱动：人影朝向玩家、缓慢摇晃、被靠近或超时后消失。
func tick(delta: float, player_pos: Vector3) -> void:
	clock += delta
	for i in range(watchers.size() - 1, -1, -1):
		var w: Dictionary = watchers[i]
		var n: Node3D = w.node
		if n == null or not is_instance_valid(n):
			watchers.remove_at(i)
			continue
		w.ttl -= delta
		var d: Vector3 = n.global_position - player_pos
		d.y = 0.0
		if w.ttl <= 0.0 or d.length() < 4.4:
			if audio != null and d.length() < 4.4:
				audio.at("extra_whisper", n.global_position + Vector3.UP * 1.4, 0.5, 300)
			props.erase(n)
			n.queue_free()
			watchers.remove_at(i)
			continue
		n.rotation.y = atan2(d.x, d.z)
		n.rotation.z = sin(clock * 1.6 + float(w.phase)) * 0.024
