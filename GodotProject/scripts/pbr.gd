extends RefCounted
class_name PBR

const BASE := "res://assets/pbr/"
const TextureGen = preload("res://scripts/texture_gen.gd")

# 90 年代老医院题材的 8K 真实扫描材质（ambientCG / Poly Haven，CC0）
# kind -> dir（目录）、prefix（文件名前缀）、ao（AO 后缀）、meters（整张贴图覆盖的真实米数）
#   tile_wall      : Tiles133D          破旧开裂白瓷砖（染青绿墙裙色）
#   ceiling        : OfficeCeiling001   矿棉板吊顶（600 格，做旧泛黄）
#   terrazzo       : Terrazzo019L       发黄旧水磨石地面
#   terrazzo_dark  : Terrazzo019L       同套深色压暗（处置室/药房暗区）
#   tile_floor     : worn_tile_floor    脏旧磨花地砖（大厅/走廊）
#   paint          : painted_plaster_wall 发黄旧涂刷墙面
const SURFACES := {
	"tile_wall": {
		"dir": "Tiles133D_8K/", "prefix": "Tiles133D_8K-JPG", "ao": "_AmbientOcclusion.jpg",
		"meters": 1.48, "rough": 0.62, "normal": 0.70, "ao_strength": 1.0,
	},
	"ceiling": {
		"dir": "OfficeCeiling001_8K/", "prefix": "OfficeCeiling001_8K-JPG", "ao": "_AmbientOcclusion.jpg",
		"meters": 2.4, "rough": 0.95, "normal": 0.55, "ao_strength": 0.8,
	},
	"terrazzo": {
		"dir": "Terrazzo019L_8K/", "prefix": "Terrazzo019L_8K-JPG", "ao": "_AmbientOcclusion.jpg",
		"meters": 2.0, "rough": 0.88, "normal": 0.35, "ao_strength": 0.8,
	},
	"terrazzo_dark": {
		"dir": "Terrazzo019L_8K/", "prefix": "Terrazzo019L_8K-JPG", "ao": "_AmbientOcclusion.jpg",
		"meters": 2.0, "rough": 0.92, "normal": 0.35, "ao_strength": 0.8,
	},
	"tile_floor": {
		"dir": "worn_tile_floor_8K/", "prefix": "worn_tile_floor_8K", "ao": "_AO.jpg",
		"meters": 2.0, "rough": 0.90, "normal": 0.45, "ao_strength": 0.9,
	},
	"paint": {
		"dir": "painted_plaster_wall_8K/", "prefix": "painted_plaster_wall_8K", "ao": "_AO.jpg",
		"meters": 2.0, "rough": 0.90, "normal": 0.35, "ao_strength": 0.6,
	},
}

# 小件金属/木作的 1K 材质（原样保留）
const SETS := {
	"floor": "Tiles141/Tiles141_1K-JPG",
	"wall": "Concrete034/Concrete034_1K-JPG",
	"plaster": "Concrete034/Concrete034_1K-JPG",
	"paint": "PaintedPlaster017/PaintedPlaster017_1K-JPG",
	"metal": "Metal027/Metal027_1K-JPG",
	"painted_metal": "PaintedMetal004/PaintedMetal004_1K-JPG",
	"wood": "Wood099/Wood099_1K-JPG",
}
static var cache: Dictionary = {}
static var uv_cache: Dictionary = {}
static var surface_cache: Dictionary = {}
static var surface_m_cache: Dictionary = {}

# 材质贴图覆盖的真实米数（供 builder 里的墙裙按段长精确平铺 UV）
static func meters(kind: String) -> float:
	if SURFACES.has(kind):
		return float(SURFACES[kind]["meters"])
	return 2.0

# 按世界尺寸（米）自动算平铺次数的面板材质：size_m = 宽 x 高
static func surface_m(kind: String, size_m: Vector2, tint: Color = Color(1, 1, 1)) -> StandardMaterial3D:
	var ck := "%s|%.4f,%.4f|%.2f,%.2f,%.2f" % [kind, size_m.x, size_m.y, tint.r, tint.g, tint.b]
	if surface_m_cache.has(ck):
		return surface_m_cache[ck]
	var m := meters(kind)
	var mm := surface(kind, Vector2(size_m.x / m, size_m.y / m), tint)
	surface_m_cache[ck] = mm
	return mm

# 医院专用复合材质：8K 真实扫描 albedo/normal/roughness/AO + 场景染色
static func surface(kind: String, repeat: Vector2 = Vector2(1, 1), tint: Color = Color(1, 1, 1)) -> StandardMaterial3D:
	var ck := "%s|%.2f,%.2f|%.2f,%.2f,%.2f" % [kind, repeat.x, repeat.y, tint.r, tint.g, tint.b]
	if surface_cache.has(ck):
		return surface_cache[ck]
	if not SURFACES.has(kind):
		return get_mat(kind, repeat, tint)
	var spec: Dictionary = SURFACES[kind]
	var base := BASE + str(spec["dir"]) + str(spec["prefix"])
	var mm := StandardMaterial3D.new()
	mm.albedo_color = tint
	mm.uv1_scale = Vector3(repeat.x, repeat.y, 1.0)
	mm.roughness = float(spec["rough"])
	mm.metallic = 0.0
	mm.metallic_specular=0.24 if kind in ["terrazzo","terrazzo_dark","tile_floor"] else 0.19
	mm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mm.set_meta("meters", float(spec["meters"]))
	var c := _load(base + "_Color.jpg")
	if c != null:
		mm.albedo_texture = c
	var n := _load(base + "_NormalGL.jpg")
	if n != null:
		mm.normal_enabled = true
		mm.normal_texture = n
		mm.normal_scale = float(spec["normal"])
	var r := _load(base + "_Roughness.jpg")
	if r != null:
		mm.roughness_texture = r
	var a := _load(base + str(spec["ao"]))
	if a != null:
		mm.ao_enabled = true
		mm.ao_texture = a
		mm.ao_light_affect = 0.25
	surface_cache[ck] = mm
	return mm

# 返回带真实 PBR 贴图的材质；repeat 为纹理平铺次数
static func get_mat(key: String, repeat: Vector2 = Vector2(1, 1), tint: Color = Color(1, 1, 1)) -> StandardMaterial3D:
	# 不同 UV 平铺不能共用同一材质，否则首次调用的 repeat 会污染后续调用。
	var ck := "%s|%.4f,%.4f|%.4f,%.4f,%.4f,%.4f" % [key, repeat.x, repeat.y, tint.r, tint.g, tint.b, tint.a]
	if cache.has(ck):
		return cache[ck]
	var mm := StandardMaterial3D.new()
	if SETS.has(key):
		var pth: String = BASE + SETS[key]
		var c := _load(pth + "_Color.jpg")
		var n := _load(pth + "_NormalGL.jpg")
		var r := _load(pth + "_Roughness.jpg")
		if c != null:
			mm.albedo_texture = c
			mm.albedo_color = tint
		if n != null:
			mm.normal_enabled = true
			mm.normal_texture = n
			mm.normal_scale = 0.45
		if r != null:
			mm.roughness_texture = r
			mm.roughness = 1.0
		if key == "metal":
			var mt := _load(pth + "_Metalness.jpg")
			if mt != null:
				mm.metallic_texture = mt
				mm.metallic = 1.0
		# UV 平铺
		if repeat != Vector2(1, 1):
			mm.uv1_scale = Vector3(repeat.x, repeat.y, 1.0)
	else:
		mm.albedo_color = tint
	mm.uv1_scale = Vector3(repeat.x, repeat.y, 1.0)
	cache[ck] = mm
	return mm

# 按世界尺寸平铺的材质（BoxMesh 每面 1x1 UV，用 uv1_scale 匹配米数）
static func tiled(key: String, meters_x: float, meters_y: float, tint: Color = Color(1, 1, 1)) -> StandardMaterial3D:
	var rep := Vector2(meters_x / 2.0, meters_y / 2.0)
	return get_mat(key, rep, tint)

static func _load(p: String) -> Texture2D:
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null

static var aged_cache:Dictionary={}
static func aged(mat:StandardMaterial3D,vertical:bool=false)->Material:
	if mat.albedo_texture==null:return mat
	if aged_cache.has(mat):return aged_cache[mat]
	var m:=ShaderMaterial.new()
	m.shader=preload("res://scripts/aged_surface.gdshader")
	m.set_shader_parameter("albedo_map",mat.albedo_texture)
	m.set_shader_parameter("normal_map",mat.normal_texture)
	m.set_shader_parameter("rough_map",mat.roughness_texture)
	m.set_shader_parameter("ao_map",mat.ao_texture)
	m.set_shader_parameter("period",float(mat.get_meta("meters",2.0)))
	m.set_shader_parameter("tint",mat.albedo_color)
	m.set_shader_parameter("wall",vertical)
	aged_cache[mat]=m
	return m
