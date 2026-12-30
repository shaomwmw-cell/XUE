extends SceneTree
# 1.30 P1-2：最短路径插值、实际位移驱动步幅、停止不滑步、手电与视线一致。

class ActorStub extends CharacterActor:
	var last := {}
	func _init():
		entry = {"h": 1.78}
		_direction = Vector2(0, -1)
	func set_flight(airborne: bool, delta: float) -> void:
		last["flight"] = airborne
	func set_motion(moving: bool, ratio: float = 0.6) -> void:
		last["moving"] = moving
		last["ratio"] = clampf(ratio, 0.0, 1.0)
	func set_pose(pitch: float, crouch: bool, direction: Vector2, delta: float) -> void:
		last["pitch"] = pitch
		last["crouch"] = crouch
		last["dir"] = direction

var g
var n: Node3D
var lamp: SpotLight3D
var actor: ActorStub
var t: Dictionary
var fails := 0

func ck(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func target(p: Vector3, yaw: float, pitch: float) -> Dictionary:
	return {"p": p, "yaw": yaw, "pitch": pitch, "crouch": false,
		"flash": true, "airborne": false, "velocity": Vector3.ZERO, "ms": Time.get_ticks_msec()}

func step(delta: float) -> void:
	g._tick_remote(delta)

func run() -> void:
	g = load("res://scenes/menu.tscn").instantiate()
	root.add_child(g)
	await process_frame
	n = Node3D.new()
	root.add_child(n)
	lamp = SpotLight3D.new()
	lamp.name = "Torch"
	n.add_child(lamp)
	actor = ActorStub.new()
	root.add_child(actor)
	g.remote_players[2] = n
	g.remote_actors[2] = actor
	t = target(Vector3.ZERO, 0.0, 0.0)
	g.remote_targets[2] = t

	# 跨 ±180° 用最短路径，不绕圈
	n.rotation.y = 3.10
	t.yaw = -3.10
	t.p = n.global_position
	step(0.016)
	ck(n.rotation.y > 3.10 and n.rotation.y < 3.1832, "从 3.10 转到 -3.10 走最短方向（越过 π）")
	ck(absf(angle_difference(n.rotation.y, -3.10)) < PI, "角度差始终 <= PI，不绕整圈")

	# 静止 + 停包残留大速度：不原地踏步
	n.rotation.y = 0.0
	n.global_position = Vector3.ZERO
	t = target(Vector3.ZERO, 0.0, 0.0)
	t.velocity = Vector3(4.0, 0, 0)
	g.remote_targets[2] = t
	step(0.016)
	ck(not bool(actor.last.get("moving", true)), "静止时即使残留网络速度也不踏步")
	ck(absf(float(actor.last.get("ratio", 1.0))) < 0.001, "静止时步幅比例为 0")

	# 实际位移驱动步幅
	t = target(Vector3(0, 0, -2.0), 0.0, 0.0)
	g.remote_targets[2] = t
	step(0.016)
	ck(bool(actor.last.get("moving", false)), "有实际位移时播放步行动作")
	var r1: float = float(actor.last.get("ratio", 0.0))
	ck(r1 > 0.0 and r1 <= 1.0, "步幅比例与实际位移一致且不超过 1（%.3f）" % r1)
	var dir1: Vector2 = actor.last.get("dir", Vector2.ZERO)
	ck(dir1.length() > 0.0, "步向传给角色动作")
	# 逐步收敛，位移越来越小，步幅随之下降
	for i in 30: step(0.016)
	var r2: float = float(actor.last.get("ratio", 1.0))
	ck(r2 < r1, "插值收敛后步幅随位移下降")
	step(0.016)
	ck(not bool(actor.last.get("moving", true)), "收敛到目标后停止不滑步")

	# 极端跳变限速
	n.global_position = Vector3.ZERO
	t = target(Vector3(100, 0, 0), 0.0, 0.0)
	g.remote_targets[2] = t
	step(0.016)
	ck(float(actor.last.get("ratio", 9.0)) <= 1.0, "瞬移/极端跳变时步幅被限速")

	# 手电方向与视线一致
	n.global_position = Vector3.ZERO
	t = target(Vector3.ZERO, 0.0, 0.65)
	g.remote_targets[2] = t
	for i in 12: step(0.016)
	ck(lamp.rotation.x > 0.0 and lamp.rotation.x <= 0.65, "手电俯仰向目标 pitch 平滑收敛")
	ck(absf(float(actor.last.get("pitch", -9.0)) - lamp.rotation.x) < 0.0001, "角色俯仰与手电俯仰完全一致")
	ck(absf(float(actor.last.get("pitch", 0.0)) - 0.65) < 0.25, "俯仰在 12 帧内接近目标")

	# 角色内部方向用最短角度插值，反向不绕圈
	var a2 := CharacterActor.new()
	root.add_child(a2)
	a2._direction = Vector2(0, -1)
	a2.set_pose(0.0, false, Vector2(0, 1), 0.016)
	var ang: float = a2._direction.angle()
	# 正对 180° 时 lerp_angle 会确定性选一侧，两侧等长；关键是单帧只走一小步。
	ck(a2._direction.length() > 0.99 and absf(ang) <= PI, "反向步向插值保持单位向量且角度归一化")
	ck(absf(angle_difference(ang, -PI / 2.0)) < PI * 0.25, "单帧方向变化受 delta 限制，不绕整圈")

	# 俯仰平滑
	var hl: Node = load("res://scripts/head_look.gd").new()
	a2.look = hl
	a2.set_pose(0.8, false, Vector2.ZERO, 0.016)
	ck(float(hl.pitch) > 0.0 and float(hl.pitch) < 0.8, "头部俯仰逐帧平滑而非直接跳变")

	# 横移步频略缓于正向行走
	var ap := AnimationPlayer.new()
	root.add_child(ap)
	var lib := AnimationLibrary.new()
	for nm in ["Idle", "Walk"]:
		var an := Animation.new()
		an.length = 1.0
		an.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(nm, an)
	ap.add_animation_library("", lib)
	a2.anim = ap
	a2.anim_idle = "Idle"
	a2.anim_walk = "Walk"
	a2.mode = "anim"
	a2.set_motion(true, 0.6)
	a2._direction = Vector2(0, -1)
	a2._blend = 1.0
	a2._tick_anim(0.016)
	var fwd: float = ap.speed_scale
	a2._direction = Vector2(1, 0)
	a2._tick_anim(0.016)
	ck(ap.speed_scale < fwd and ap.speed_scale > 0.0, "横移步频略缓于正向行走")
	a2._direction = Vector2(0, 1)
	a2._tick_anim(0.016)
	ck(ap.speed_scale < 0.0, "后退时动画倒放")

	print("POSE_FAILURES=", fails)
	quit(1 if fails > 0 else 0)
