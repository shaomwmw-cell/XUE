extends SceneTree
# 1.30 P1-1：26 种皮肤在 60/74/82 度视野角下的握点、手电偏移与伸手幅度边界。

var p
var fails := 0

func ck(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	p = PlayerController.new()
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 60.0
	cam.near = 0.06
	var sl := SpotLight3D.new()
	sl.name = "SpotLight3D"
	cam.add_child(sl)
	p.add_child(cam)
	root.add_child(p)
	await process_frame
	p.setup(Node3D.new(), null)

	ck(CharacterRoster.ENTRIES.size() == 26, "花名册共 26 种外观")
	ck(p.hand_eye != null, "手持层相机已登记")
	var styles := {}
	var worst_arm := 0.0
	var worst_reach := 0.0
	for e in CharacterRoster.ENTRIES:
		var id: String = str(e.id)
		var style: String = str(e.get("style", "duty"))
		styles[style] = true
		p.set_character(id)
		var fit: Dictionary = PlayerController.HAND_FITS.get(style, PlayerController.HAND_FITS["duty"])
		ck(p.fit_scale > 0.55 and p.fit_scale < 0.85, "%s 握持缩放 %.3f 在安全区" % [id, p.fit_scale])
		ck(p.fit_yaw > 0.15 and p.fit_yaw < 0.35, "%s 机位偏航 %.3f 在安全区" % [id, p.fit_yaw])
		ck(p.fit_flash.z < -0.02 and p.fit_flash.z > -0.08, "%s 手电偏移不穿进镜头" % id)
		ck((p.fit_flash - fit["flash"]).length() < 0.0001, "%s 手电偏移按风格配置" % id)
		ck(p.fingers.size() == 5 and p.reach_hand != null, "%s 伸手动作共用五指骨架" % id)
		for fov in [60.0, 74.0, 82.0]:
			p._sync_hand_fov(fov)
			var k: float = tan(deg_to_rad(fov * 0.5)) / tan(deg_to_rad(30.0))
			ck(absf(p.fit_fov_k - k) < 0.0001, "%s / FOV %.0f 握点按 tan(fov/2) 补偿" % [id, fov])
			ck(absf(p.hand_eye.fov - fov) < 0.0001, "%s / FOV %.0f 手持层与主相机同视野" % [id, fov])
			# 屏幕相对位置由 x/|z| 与 FOV 共同决定；握点与深度同步缩放才能保持不变。
			var ratio: float = p.fit_arm.x / maxf(0.001, -p.fit_arm.z)
			ck(ratio > 0.40 and ratio < 0.75 and p.fit_arm.z > -0.95 and p.fit_arm.z < -0.42,
				"%s / FOV %.0f 袖口不穿模、不出画" % [id, fov])
			ck(p.reach_factor > 0.70 and p.reach_factor <= 1.45,
				"%s / FOV %.0f 伸手幅度 %.3f 在安全区" % [id, fov, p.reach_factor])
			worst_arm = maxf(worst_arm, p.fit_arm.x)
			worst_reach = maxf(worst_reach, p.reach_factor)
		# 伸手动画随体型与视野缩放，共用同一条动作曲线
		p._sync_hand_fov(74.0)
		p.action_kind = "door"
		p.use_elapsed = 0.5
		p._process(0.001)
		var expect: Vector3 = Vector3(-0.31 + 0.19, -0.44 + 0.335, -0.24 - 0.27) * p.reach_factor
		ck(p.reach_hand.position.distance_to(expect) < 0.001, "%s 伸手轨迹按幅度缩放且动作共用" % id)
		p.use_elapsed = 1.0
		p.action_kind = ""
		p._process(0.001)
	ck(styles.size() >= 6, "覆盖 %d 种服装风格分组" % styles.size())
	print("[FIT] 最外侧握点 x=%.3f, 最大伸手幅度 %.3f" % [worst_arm, worst_reach])

	# FOV 变化不改变手电偏移，只缩放握点与伸手幅度
	p.set_character("default")
	p._sync_hand_fov(60.0)
	var a60: Vector3 = p.fit_arm
	var f60: Vector3 = p.fit_flash
	p._sync_hand_fov(82.0)
	ck(p.fit_arm.z < a60.z and p.fit_flash.distance_to(f60) < 0.0001, "宽视野下握点后移、手电偏移不变")
	ck(p.reach_factor > 1.0, "宽视野下伸手幅度相应放大")

	print("FP_FIT_FAILURES=", fails)
	quit(1 if fails > 0 else 0)
