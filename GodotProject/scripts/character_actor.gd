extends Node3D
class_name CharacterActor
## 人物模型驱动器：第一人称低头身体 / 联机替身 共用（1.19 起固定第一人称，无第三人称）。
## 有动画片段（KayKit / Vuena）→ 播放 Idle / Walk / Run；只有骨骼 → 程序化摆腿摆臂；静态网格 → 整体起伏。

var char_id := ""
var entry: Dictionary = {}
var model: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var anim_idle := ""
var anim_walk := ""
var anim_run := ""
var mode := "static"  # anim / proc / static
var head_bone := -1
var bones := {}  # thigh_l thigh_r shin_l shin_r arm_l arm_r spine
var _base := {}
var _model_home := Vector3.ZERO
var _model_rot := Vector3.ZERO
var _moving := false
var _ratio := 0.0
var _blend := 0.0
var _phase := 0.0
var _breath := 0.0
var _head_hidden := false
var _current_clip := ""
var fp_mode := false

const StaticRig = preload("res://scripts/static_rig.gd")
const HeadLook = preload("res://scripts/head_look.gd")
var look: HeadLook
var _stride_axes := {}
var _direction := Vector2(0, -1)
var _crouch := 0.0
var _floating := false

func setup(id: String, opts: Dictionary = {}) -> bool:
	char_id = id
	entry = CharacterRoster.find(id)
	if entry.is_empty():
		return false
	fp_mode = bool(opts.get("fp", false))
	model = CharacterRoster.make_model(CharacterRoster.model_id(id), self, opts)
	if model == null:
		return false
	_model_home = model.position
	_model_rot = model.rotation
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		skeleton = skels[0] as Skeleton3D
	elif id.begins_with("m_"):
		skeleton = StaticRig.bind(model, id, float(entry.h))
		_floating = id in StaticRig.FLOATING
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton != null:
		_scan_bones()
		look = HeadLook.new()
		look.head = head_bone
		look.actor = self
		if fp_mode:
			for key in ["arm_l","arm_r"]:
				if bones.has(key): look.arms.append(bones[key])
		skeleton.add_child(look)
	if anim != null:
		var names := anim.get_animation_list()
		anim_idle = _pick(names, ["Idle", "idle", "Idle_B"])
		anim_walk = _pick(names, ["Walking_A", "walk", "Walking_B", "Walking_C"])
		anim_run = _pick(names, ["Running_A", "run"])
	if anim_idle != "" or anim_walk != "":
		mode = "anim"
		anim.play(anim_idle if anim_idle != "" else anim_walk)
		for clip in [anim_idle, anim_walk, anim_run]:
			if clip != "": anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	elif skeleton != null:
		if bones.has("thigh_l") or bones.has("thigh_r") or bones.has("arm_l"):
			mode = "proc"
		else:
			mode = "static"
	else:
		mode = "static"
	return true

static func _pick(names: PackedStringArray, wanted: Array) -> String:
	for w in wanted:
		if names.has(w):
			return w
	return ""

var in_air := false
var impact := 0.0

func set_flight(airborne: bool, delta: float) -> void:
	if in_air and not airborne: impact = 1.0
	in_air = airborne
	impact = move_toward(impact, 0.0, delta * 4.0)
	if look != null and not _floating:
		look.tuck = move_toward(look.tuck, 1.0 if airborne else 0.0, delta * 8.0)

func set_pose(pitch: float, crouch: bool, direction: Vector2, delta: float) -> void:
	_crouch = move_toward(_crouch, float(crouch), delta * 5.0)
	# 1.30 P1-2：方向与俯仰都做最短/平滑过渡，10Hz 位姿采样下不抖头、不突然换步向。
	if direction.length_squared() > 0.01:
		var d := direction.normalized()
		if _direction.length_squared() < 0.001: _direction = d
		else:
			var w := clampf(delta * 12.0, 0.0, 1.0)
			_direction = Vector2.from_angle(lerp_angle(_direction.angle(), d.angle(), w))
	if look != null:
		look.pitch = lerpf(float(look.pitch), clampf(pitch, -0.82, 0.82), clampf(delta * 10.0, 0.0, 1.0))
	var tilt := clampf(pitch, -1.2, 1.2) * 0.20 if not fp_mode else 0.0
	rotation.x = tilt - _crouch * 0.13
	scale.y = 1.0 - _crouch * 0.29 - impact * 0.105

func _scan_bones() -> void:
	var n := skeleton.get_bone_count()
	var side_rx := RegEx.new()
	side_rx.compile("(^|[^a-z])(l|left)([^a-z]|$)")
	var side_rx_r := RegEx.new()
	side_rx_r.compile("(^|[^a-z])(r|right|rgt)([^a-z]|$)")
	for i in n:
		var nm := skeleton.get_bone_name(i).to_lower()
		if nm.length() < 3:
			continue
		var is_l := side_rx.search(nm) != null or nm.contains("_left")
		var is_r := (side_rx_r.search(nm) != null or nm.contains("_right")) and not is_l
		if (nm == "head" or nm.ends_with(".head") or nm.ends_with(" head") or nm.ends_with("_head") or nm.ends_with(":head") or nm.contains("c_head")) and not nm.contains("fore"):
			if head_bone < 0:
				head_bone = i
		elif nm.contains("thigh") or nm.contains("upperleg") or nm.contains("upleg"):
			if is_l and not bones.has("thigh_l"):
				bones["thigh_l"] = i
			elif is_r and not bones.has("thigh_r"):
				bones["thigh_r"] = i
		elif nm.contains("calf") or nm.contains("shin") or nm.contains("lowerleg"):
			if is_l and not bones.has("shin_l"):
				bones["shin_l"] = i
			elif is_r and not bones.has("shin_r"):
				bones["shin_r"] = i
		elif nm.contains("forearm") or nm.contains("lowerarm") or nm.contains("lower_arm") or nm.contains("elbow"):
			if is_l and not bones.has("forearm_l"):
				bones["forearm_l"] = i
			elif is_r and not bones.has("forearm_r"):
				bones["forearm_r"] = i
		elif nm.contains("upperarm") or nm.contains("upper_arm") or nm.contains("leftarm") or nm.contains("rightarm") or nm.contains("upper arm"):
			if is_l and not bones.has("arm_l"):
				bones["arm_l"] = i
			elif is_r and not bones.has("arm_r"):
				bones["arm_r"] = i
		elif nm.contains("spine") or nm.contains("chest"):
			if not bones.has("spine"):
				bones["spine"] = i
	for key in bones:
		_base[key] = skeleton.get_bone_rest(bones[key]).basis.get_rotation_quaternion()
	if CharacterRoster.model_id(char_id).begins_with("rb_") or char_id == "shino": _relax_arms()
	# Rocketbox 和 VRM 的局部弯曲轴不同，按人物坐标计算每个骨骼的轴。
	var xf := Transform3D.IDENTITY
	var node: Node3D = skeleton
	while node != self:
		xf = node.transform * xf
		node = node.get_parent()
	for key in _base:
		var basis := xf.basis * skeleton.get_bone_global_pose(bones[key]).basis
		_stride_axes[key] = basis.orthonormalized().inverse()

## T-pose 绑定的模型（VRM / Rocketbox 等）在 proc 模式下把上臂放下来，
## 否则站立时双臂平举很出戏。逐轴试转，取“手部最低且不越过身体中线”的姿势。
func _relax_arms() -> void:
	if skeleton == null:
		return
	for side in ["l", "r"]:
		var arm_key: String = "arm_" + str(side)
		if not bones.has(arm_key):
			continue
		var hand: int = -1
		for hi in skeleton.get_bone_count():
			var hn: String = str(skeleton.get_bone_name(hi)).to_lower()
			if (hn.contains("hand") or hn.contains("wrist")) and _side_of(hn) == str(side):
				hand = hi
				if bones.get("hand_" + side, -1) < 0:
					bones["hand_" + side] = hi
				break
		if hand < 0:
			continue
		var ib := int(bones[arm_key])
		skeleton.set_bone_pose_rotation(ib, _base[arm_key])
		var rest_pos: Vector3 = skeleton.get_bone_global_pose(hand).origin
		var best_q: Quaternion = _base[arm_key]
		var best_y: float = rest_pos.y
		var axes := [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, Vector3(1, 1, 0).normalized(), Vector3(1, 0, 1).normalized(), Vector3(0, 1, 1).normalized()]
		for axis in axes:
			for ang in [0.55, 0.75, 0.95, 1.15, 1.35, -0.55, -0.75, -0.95, -1.15, -1.35]:
				var q: Quaternion = _base[arm_key] * Quaternion(axis, ang)
				skeleton.set_bone_pose_rotation(ib, q)
				var p: Vector3 = skeleton.get_bone_global_pose(hand).origin
				if signf(p.x) != signf(rest_pos.x) and absf(rest_pos.x) > 0.01:
					continue
				if p.y < best_y - 0.002:
					best_y = p.y
					best_q = q
		skeleton.set_bone_pose_rotation(ib, best_q)
		_base[arm_key] = best_q

static func _side_of(nm: String) -> String:
	var l := false
	var r := false
	for tok in nm.replace("_", " ").replace("-", " ").replace(".", " ").replace(":", " ").split(" ", false):
		if tok == "l" or tok == "left":
			l = true
		elif tok == "r" or tok == "right" or tok == "rgt":
			r = true
	if l and not r:
		return "l"
	if r and not l:
		return "r"
	if l and r:
		return "l"
	return ""

func set_motion(moving: bool, ratio: float = 0.6) -> void:
	_moving = moving
	_ratio = clampf(ratio, 0.0, 1.0)

func set_head_hidden(hide: bool) -> void:
	if skeleton == null or head_bone < 0 or hide == _head_hidden:
		return
	_head_hidden = hide
	look.hidden = hide

func has_head_bone() -> bool:
	return head_bone >= 0

func set_shadows(on: bool) -> void:
	if model == null:
		return
	var sm := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in model.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = sm

func _process(delta: float) -> void:
	if model == null:
		return
	_blend = move_toward(_blend, 1.0 if _moving else 0.0, delta * 5.0)
	match mode:
		"anim":
			_tick_anim(delta)
		"proc":
			_tick_proc(delta)
		_:
			_tick_static(delta)

func _tick_anim(delta: float) -> void:
	if anim == null:
		return
	var clip := anim_idle
	if _blend > 0.55:
		clip = anim_run if (anim_run != "" and _ratio > 0.72) else anim_walk
	if clip == "":
		clip = anim_walk if (anim_idle == "" and anim_walk != "") else anim_idle
	if clip != "" and clip != _current_clip:
		_current_clip = clip
		anim.play(clip, 0.18)
	if clip != "":
		var base_speed := 1.0
		if clip == anim_walk:
			# 步频跟实际位移比例走；横移时略缓，避免侧移看起来像原地快跑。
			base_speed = lerpf(0.75, 1.45, clampf((_ratio - 0.3) / 0.4, 0.0, 1.0))
			base_speed *= lerpf(1.0, 0.84, absf(_direction.x))
		elif clip == anim_run:
			base_speed = lerpf(0.85, 1.25, clampf((_ratio - 0.7) / 0.3, 0.0, 1.0))
		anim.speed_scale = -base_speed if _moving and _direction.y > 0.5 else base_speed

func _tick_proc(delta: float) -> void:
	_breath += delta
	var run := _ratio > 0.72
	var rate := (9.6 if run else 6.4) * lerpf(0.55, 1.0, _blend)
	_phase += delta * rate * (_blend if _moving else 0.0)
	# 停止时相位缓慢归零，避免僵在半步。
	if not _moving:
		_phase = lerpf(_phase, round(_phase / PI) * PI, clampf(delta * 6.0, 0.0, 1.0))
	var amp := _blend * (0.72 if run else 0.5)
	if _floating:
		model.position.y = _model_home.y + 0.05 + 0.05 * sin(_breath * 2.8) + _blend * 0.07
		amp = 0.0
	elif char_id in StaticRig.LONG_SKIRT:
		amp *= 0.56
	var sw := sin(_phase) * amp
	var breath := sin(_breath * 1.7) * 0.012
	if skeleton == null:
		return
	for key in ["thigh_l", "thigh_r", "shin_l", "shin_r", "arm_l", "arm_r", "spine"]:
		if not bones.has(key):
			continue
		var bq: Quaternion = _base[key]
		var ang := 0.0
		match key:
			"thigh_l": ang = sw
			"thigh_r": ang = -sw
			"shin_l": ang = maxf(0.0, -sin(_phase + 0.4)) * amp * 1.35
			"shin_r": ang = maxf(0.0, sin(_phase + 0.4)) * amp * 1.35
			"arm_l": ang = -sw * 0.62 + breath
			"arm_r": ang = sw * 0.62 - breath
			"spine": ang = 0.035 * _blend + breath * 0.4
		var axis := Vector3.RIGHT
		if key.begins_with("thigh"):
			axis = Vector3(-_direction.y, 0, _direction.x)
			ang += _crouch * 0.46 * axis.x
		elif key.begins_with("shin"):
			ang = -ang - _crouch * 0.78
		var local_axis: Vector3 = _stride_axes[key] * axis
		skeleton.set_bone_pose_rotation(bones[key], bq * Quaternion(local_axis.normalized(), ang))

func _tick_static(delta: float) -> void:
	_breath += delta
	if _moving:
		_phase += delta * (9.2 if _ratio > 0.72 else 6.2)
	var bob := absf(sin(_phase)) * 0.028 * _blend if _moving else sin(_breath * 1.7) * 0.006
	model.position = _model_home + Vector3(0, bob, 0)
	model.rotation = _model_rot + Vector3(-0.045 * _blend, 0, sin(_phase) * 0.035 * _blend)
