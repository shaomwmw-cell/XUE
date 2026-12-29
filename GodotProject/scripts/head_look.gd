extends SkeletonModifier3D

# 在 AnimationPlayer 写入骨骼之后处理抬头和第一人称裁切，不累积旋转。
var head := -1
var arms: Array[int] = []
var pitch := 0.0
var hidden := false
var actor: Node3D

func _process_modification() -> void:
	var rig := get_skeleton()
	if head < 0 or rig == null: return
	if hidden:
		rig.set_bone_pose_scale(head, Vector3.ONE * 0.001)
		for idx in arms: rig.set_bone_pose_scale(idx, Vector3.ONE * 0.001)
	elif absf(pitch) > 0.001:
		var pose := rig.get_bone_global_pose(head)
		var axis := rig.global_basis.inverse() * actor.global_basis.x
		pose.basis = Basis(axis.normalized(), pitch) * pose.basis
		rig.set_bone_global_pose(head, pose)
