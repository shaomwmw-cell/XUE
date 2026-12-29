extends SubViewportContainer

# 一个透明视口共用相机、主光和轮廓光。隐藏大厅时停止更新模型。
var view := SubViewport.new()
var cast: Dictionary = {}
var slots := 1

func setup(count: int) -> void:
	slots = count
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.14
	camera.position = Vector3(0,0.98,4)
	view.add_child(camera)
	# 让脚底贴住台面，避免人物悬在背景轮椅上。
	camera.rotation.x = -0.095
	camera.position.y += 0.38
	var platforms := Node3D.new()
	view.add_child(platforms)
	for i in slots:
		var x := (i - (slots - 1) * 0.5) * 2.14 * size.x / size.y / slots
		var builder = preload("res://scripts/builder.gd")
		builder.cyl(platforms,0.56,0.043,Vector3(x,-0.023,0),builder.m("plinth",Color("172928"),0.48),40)
		builder.torus(platforms,0.54,0.008,Vector3(x,0,0),builder.m("rim",Color("80b4aa"),0.5))

	for side in [1,-1]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-29,36,0) if side == 1 else Vector3(-18,-140,0)
		light.light_color = Color("ffe2bc") if side == 1 else Color("82dcd6")
		light.light_energy = 1.48 if side == 1 else 1.1
		view.add_child(light)
	visibility_changed.connect(_update_visibility)
	_update_visibility()

func _update_visibility() -> void:
	view.process_mode = Node.PROCESS_MODE_INHERIT if is_visible_in_tree() else Node.PROCESS_MODE_DISABLED

func dress(index: int, skin: String) -> void:
	if cast.has(index):
		if cast[index].char_id == skin: return
		cast[index].queue_free()
		cast.erase(index)
	if skin.is_empty(): return
	var actor := CharacterActor.new()
	view.add_child(actor)
	if not actor.setup(skin):
		actor.queue_free()
		return
	actor.set_shadows(false)
	actor.rotation.y = PI + (0.23 if slots == 1 else (index - 1.5) * 0.1)
	actor.position.x = (index - (slots - 1) * 0.5) * 2.14 * size.x / size.y / slots
	cast[index] = actor
