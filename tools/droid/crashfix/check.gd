extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := str(ProjectSettings.get_setting("application/run/main_scene"))
	print("entry: ", path)
	if path != "res://scenes/menu.tscn":
		quit(1)
		return
	var scene := (load(path) as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var net: Node = scene.get("net")
	if net == null or not net.is_node_ready() or net != root.get_node_or_null("NetSession") or net.get("active") or scene.get("loading") == null:
		quit(2)
		return
	if not scene.get("menu").visible or scene.get("lobby_slots").size() != 4:
		quit(3)
		return
	scene.call("_open_multiplayer")
	var version: int = net.call("_local_version")
	if not scene.get("multiplayer_panel").visible or not scene.get("direct_hint").text.contains("v%d" % version):
		quit(4)
		return
	print("SHARE_OK v", version)
	quit()
