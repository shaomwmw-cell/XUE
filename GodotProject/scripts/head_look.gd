extends SkeletonModifier3D

# 在 AnimationPlayer 写入骨骼之后处理抬头和第一人称裁切，不累积旋转。
var head := -1
var arms: Array[int] = []
var pitch := 0.0
var hidden := false
var tuck := 0.0
var actor: Node3D

func _process_modification() -> void:
	var rig := get_skeleton()
	if head < 0 or rig == null: return
	if tuck > 0.0:
		for key in ["thigh_l", "thigh_r", "shin_l", "shin_r"]:
			if not actor.bones.has(key): continue
			var index: int = actor.bones[key]
			var axis_local: Vector3 = actor._stride_axes[key] * Vector3.RIGHT
			var amount := -0.88 if key.begins_with("shin") else (0.66 if key == "thigh_l" else 0.38)
			rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index) * Quaternion(axis_local.normalized(), amount * tuck))
	if hidden:
		rig.set_bone_pose_scale(head, Vector3.ONE * 0.001)
		for idx in arms: rig.set_bone_pose_scale(idx, Vector3.ONE * 0.001)
	elif absf(pitch) > 0.001:
		var pose := rig.get_bone_global_pose(head)
		var axis := rig.global_basis.inverse() * actor.global_basis.x
		pose.basis = Basis(axis.normalized(), pitch) * pose.basis
		rig.set_bone_global_pose(head, pose)
