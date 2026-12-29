extends SceneTree

const Models = preload("res://scripts/models.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	for key in Models.FILES.keys():
		var node: Node = Models.instance(key, holder, Vector3.ZERO, 0.0, 1.0)
		var b := AABB()
		var found := false
		for ch in Models._all_meshes(node):
			var mi := ch as MeshInstance3D
			if mi.mesh == null:
				continue
			var mb: AABB = mi.global_transform * mi.mesh.get_aabb()
			b = mb if not found else b.merge(mb)
			found = true
		print("MODEL ", key, " size_at_h1=", _v(b.size), " pos=", _v(b.position))
		node.queue_free()
	quit(0)

func _v(v: Vector3) -> String:
	return "(" + str(snappedf(v.x, 0.02)) + "," + str(snappedf(v.y, 0.02)) + "," + str(snappedf(v.z, 0.02)) + ")"
