extends RefCounted
class_name Models

const BASE := "res://assets/models/"
const FILES := {
	"wheelchair": "wheelchair_01/wheelchair_01_1k.gltf",
	"bed": "old_bed_frame/old_bed_frame_1k.gltf",
	"medbox": "medical_box/medical_box_1k.gltf",
	"clock": "wall_clock/wall_clock_1k.gltf",
	"trash": "metal_trash_can/metal_trash_can_1k.gltf",
	"cart": "industrial_storage_cart/industrial_storage_cart_1k.gltf",
	"desk_lamp": "desk_lamp_arm_01/desk_lamp_arm_01_1k.gltf",
	"bench": "painted_wooden_bench/painted_wooden_bench_1k.gltf",
	"cabinet": "vintage_cabinet_01/vintage_cabinet_01_1k.gltf",
	"hang_lamp": "hanging_industrial_lamp/hanging_industrial_lamp_1k.gltf",
	"bottle": "bleach_bottle/bleach_bottle_1k.gltf",
	"fire_alarm": "fire_alarm/fire_alarm_1k.gltf",
	"stool": "metal_stool_01/metal_stool_01_1k.gltf",
	"binder": "binder_notebook/binder_notebook_1k.gltf",
	"bookshelf": "wooden_bookshelf_worn/wooden_bookshelf_worn_1k.gltf",
	"extinguisher": "korean_fire_extinguisher_01/korean_fire_extinguisher_01_1k.gltf",
	"pipes": "modular_industrial_pipes_01/modular_industrial_pipes_01_1k.gltf",
	# === 90 年代门诊楼真实 CC0 家具（Poly Haven 1K GLTF，替换程序化几何） ===
	"waiting_chair": "plastic_monobloc_chair_01/plastic_monobloc_chair_01_1k.gltf",
	"wood_chair": "painted_wooden_chair_01/painted_wooden_chair_01_1k.gltf",
	"office_desk": "metal_office_desk/metal_office_desk_1k.gltf",
	"drawer_cabinet": "drawer_cabinet/drawer_cabinet_1k.gltf",
	"steel_shelves": "steel_frame_shelves_01/steel_frame_shelves_01_1k.gltf",
	"nightstand": "painted_wooden_nightstand/painted_wooden_nightstand_1k.gltf",
	"tool_cart": "tool_cart/tool_cart_1k.gltf",
	"wood_cabinet": "painted_wooden_cabinet/painted_wooden_cabinet_1k.gltf",
	"wet_sign": "WetFloorSign_01/WetFloorSign_01_1k.gltf",
	"clipboard": "clipboard/clipboard_1k.gltf",
	"sofa": "sofa_02/sofa_02_1k.gltf",
	"console": "ClassicConsole_01/ClassicConsole_01_1k.gltf",
	"ai_stretcher": "ai/stretcher.glb",
	"ai_lantern": "ai/white_lantern.glb",
	"ai_paper_doll": "ai/paper_doll_mobile.glb",
	"ai_shroud": "ai/shroud_figure.glb",
}
const HEIGHTS := {
	"wheelchair": 0.95, "bed": 0.75, "medbox": 0.28, "clock": 0.34,
	"trash": 0.62, "cart": 0.85, "desk_lamp": 0.48, "bench": 0.86,
	"cabinet": 1.85, "hang_lamp": 0.45, "bottle": 0.26, "fire_alarm": 0.18,
	"stool": 0.48, "binder": 0.06, "bookshelf": 1.85, "extinguisher": 0.55,
	"pipes": 1.0,
	"waiting_chair": 0.82, "wood_chair": 0.85, "office_desk": 0.78,
	"drawer_cabinet": 0.90, "steel_shelves": 1.80, "nightstand": 0.72,
	"tool_cart": 0.90, "wood_cabinet": 1.85, "wet_sign": 0.60,
	"clipboard": 0.30, "sofa": 0.85, "console": 0.85,
	"ai_stretcher": 0.96, "ai_lantern": 0.62,
	"ai_paper_doll": 1.32, "ai_shroud": 1.78,
}
static var cache: Dictionary = {}

static var local_bounds := {}
static var pending_models := {}
static var upcoming:Array = []

# Only prefetch props in this chapter, and never instantiate or change the scene off-thread.
static func prepare_mobile(ch:int)->void:
	upcoming = ["office_desk","medbox","bottle","extinguisher","bench","ai_paper_doll","trash","cabinet","wheelchair","desk_lamp","bed","ai_shroud"] if ch==0 else ["bed","nightstand","wood_chair","medbox"]
	pump_mobile()

static func pump_mobile()->void:
	for k in pending_models.keys():
		var path:String=pending_models[k]
		if ResourceLoader.load_threaded_get_status(path)!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_finish_request(k)
	while pending_models.size()<2 and not upcoming.is_empty():
		var key:String=upcoming.pop_front()
		if cache.has(key) or pending_models.has(key):continue
		var path:String=BASE+FILES[key]
		if ResourceLoader.load_threaded_request(path,"PackedScene")==OK:
			pending_models[key]=path

static func _finish_request(key:String)->void:
	var loaded:=ResourceLoader.load_threaded_get(pending_models[key]) as PackedScene
	pending_models.erase(key)
	if loaded!=null:cache[key]=loaded

# pos.x/z 是模型包围盒中心，pos.y 是模型底部高度（地面传 0，桌面传桌面高度）。
# target_w / target_d 仅在需要适配家具尺寸时使用；其余模型按高度等比缩放。
static func instance(key: String, parent: Node3D, pos: Vector3, rot_y: float = 0.0, target_h: float = -1.0, target_w: float = -1.0, target_d: float = -1.0) -> Node3D:
	if pending_models.has(key):_finish_request(key)
	if not cache.has(key):
		var p: String = BASE + str(FILES.get(key, ""))
		if not ResourceLoader.exists(p):
			push_warning("Model missing: " + p)
			return Node3D.new()
		cache[key] = load(p) as PackedScene
	var ps: PackedScene = cache[key]
	if ps == null:
		return Node3D.new()
	var node := ps.instantiate()
	parent.add_child(node)

	# 1) 归零后在模型根节点的局部空间测量包围盒。
	node.position = Vector3.ZERO
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	var bounds:AABB=local_bounds.get(key,AABB())
	var found:=local_bounds.has(key)
	if not found:
		node.force_update_transform()
		var root_inverse: Transform3D = node.global_transform.affine_inverse()
		for ch in _all_meshes(node):
			var mi := ch as MeshInstance3D
			if mi.mesh == null:
				continue
			# mi.global_transform 已包含模型根变换；先转回根节点局部坐标，避免重复乘根变换。
			var mesh_to_root: Transform3D = root_inverse * mi.global_transform
			var mesh_bounds: AABB = mesh_to_root * mi.mesh.get_aabb()
			if not found:
				bounds = mesh_bounds; found = true
			else:
				bounds = bounds.merge(mesh_bounds)
		if found:local_bounds[key]=bounds

	# 2) 按实际包围盒缩放。桌椅/柜架可指定宽深，避免参数被忽略后挤进墙或相邻家具。
	if found and bounds.size.y > 0.0001:
		var h: float = target_h if target_h > 0.0 else float(HEIGHTS.get(key, 1.0))
		var base_scale := h / bounds.size.y
		var model_scale := Vector3.ONE * base_scale
		if target_w > 0.0 and bounds.size.x > 0.0001:
			model_scale.x = target_w / bounds.size.x
		if target_d > 0.0 and bounds.size.z > 0.0001:
			model_scale.z = target_d / bounds.size.z
		node.scale = model_scale
		node.rotation.y = rot_y
		# 用同一份根局部包围盒对齐，不能把已缩放后的 global_transform 再乘一次。
		var center := bounds.get_center()
		var anchor := Vector3(center.x * model_scale.x, bounds.position.y * model_scale.y, center.z * model_scale.z)
		node.position = pos - Basis(Vector3.UP, rot_y) * anchor
	else:
		node.position = pos
		node.rotation.y = rot_y
	node.force_update_transform()
	return node

static func _all_meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_all_meshes(c))
	return out
