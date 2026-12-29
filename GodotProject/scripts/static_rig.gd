extends RefCounted

# mint.gg 的单网格人物没有蒙皮。以校正过朝向的站立身高计算关节和权重，
# 只缓存共享的网格，姿势和骨骼由每个玩家独立持有。
static var meshes := {}
const FLOATING := ["m_ghost", "m_anime_ghost", "m_reaper"]
const LONG_SKIRT := ["m_zombie_woman", "m_white_dress", "m_anime_vampire", "m_doll"]

static func bind(model: Node3D, id: String, height: float) -> Skeleton3D:
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	if parts.size() != 1: return null
	var mi := parts[0] as MeshInstance3D
	var xf := mi.transform
	var parent := mi.get_parent() as Node3D
	while parent != model:
		xf = parent.transform * xf
		parent = parent.get_parent() as Node3D
	xf = model.transform * xf
	var rig := Skeleton3D.new()
	model.add_child(rig)
	rig.transform = model.transform.affine_inverse()
	var neck := 0.74 if id == "m_doll" else 0.82
	_joint(rig, "Spine", -1, Vector3(0, 0.52, 0) * height)
	_joint(rig, "Head", 0, Vector3(0, neck - 0.52, 0) * height)
	for side in [-1, 1]:
		var suffix := "_L" if side < 0 else "_R"
		var hip := _joint(rig, "Thigh" + suffix, -1, Vector3(0.059 * side, 0.48, 0) * height)
		_joint(rig, "Shin" + suffix, hip, Vector3(0, -0.225, 0) * height)
		_joint(rig, "UpperArm" + suffix, 0, Vector3(0.107 * side, 0.24, 0) * height)
	if not meshes.has(id):
		meshes[id] = _skin(mi.mesh, xf, height, neck, id)
	mi.get_parent().remove_child(mi)
	mi.mesh = meshes[id]
	mi.transform = Transform3D.IDENTITY
	mi.skin = rig.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	rig.add_child(mi)
	rig.reset_bone_poses()
	return rig

static func _joint(rig: Skeleton3D, label: String, parent: int, pivot: Vector3) -> int:
	var idx := rig.add_bone(label)
	rig.set_bone_parent(idx, parent)
	rig.set_bone_rest(idx, Transform3D(Basis.IDENTITY, pivot))
	return idx

static func _skin(source: Mesh, xf: Transform3D, h: float, neck: float, id: String) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = xf * arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var indices := PackedInt32Array()
		var weights := PackedFloat32Array()
		indices.resize(points.size() * 4)
		weights.resize(indices.size())
		var rotation := xf.basis.orthonormalized()
		for i in points.size():
			normals[i] = rotation * normals[i]
			var k := i * 4
			if not tangents.is_empty():
				var t := rotation * Vector3(tangents[k], tangents[k+1], tangents[k+2])
				tangents[k] = t.x
				tangents[k+1] = t.y
				tangents[k+2] = t.z
			var p := points[i] / h
			var hip := 2 if p.x < 0 else 5
			# 关节处混合权重，裙摆中线随躯干，避免左右腿把布料拉开。
			var leg := 1.0 - smoothstep(0.38, 0.52, p.y)
			if id in LONG_SKIRT:
				leg *= smoothstep(0.0, 0.052, absf(p.x))
			var shin := leg * (1.0 - smoothstep(0.21, 0.30, p.y))
			var arm := smoothstep(0.09, 0.135, absf(p.x)) * smoothstep(0.37, 0.49, p.y) * (1.0 - smoothstep(0.72, 0.81, p.y))
			if id in FLOATING or id == "m_necro": arm = 0.0
			var head := smoothstep(neck - 0.05, neck + 0.04, p.y)
			indices[k] = 0
			indices[k+1] = hip
			indices[k+2] = hip + 1
			indices[k+3] = 1 if head > 0.0 else hip + 2
			var upper := maxf(arm, head)
			weights[k] = (1.0 - leg) * (1.0 - upper)
			weights[k+1] = (leg - shin) * (1.0 - upper)
			weights[k+2] = shin * (1.0 - upper)
			weights[k+3] = upper
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty(): arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_BONES] = indices
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(surface, source.surface_get_material(surface))
	return result
