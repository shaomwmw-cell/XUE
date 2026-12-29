extends SceneTree

const Models = preload("res://scripts/models.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var h := Node3D.new()
	root.add_child(h)
	var n := Models.instance("ai_stretcher", h, Vector3.ZERO, 0.0, 0.96, 0.84, 2.05)
	for ch in Models._all_meshes(n):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		print("PART y=", snappedf(b.position.y, 0.01), "..", snappedf(b.position.y + b.size.y, 0.01),
			" x=", snappedf(b.position.x, 0.01), "..", snappedf(b.position.x + b.size.x, 0.01),
			" z=", snappedf(b.position.z, 0.01), "..", snappedf(b.position.z + b.size.z, 0.01))
	quit(0)
