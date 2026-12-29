extends RefCounted
class_name CharacterRoster
## 值班人员（人物）花名册：可选人物清单、持久化、模型实例化与贴图修正。
## 模型来源与许可见 设计文档/人物模型候选-2026-12-29.md 与 assets/characters/README。

const DIR := "res://assets/characters/"
const THUMB_DIR := "res://assets/characters/thumbs/"
const CFG_PATH := "user://character.cfg"
const DEFAULT_ID := "default"
const STYLES := [
	["all", "全部"], ["duty", "值班"], ["real", "写实"], ["anime", "动漫"],
	["horror", "恐怖"], ["blocky", "方块"], ["lowpoly", "低模"],
]
const STYLE_NAME := {
	"duty": "值班", "real": "写实", "anime": "动漫", "horror": "恐怖", "blocky": "方块", "lowpoly": "低模",
}
# 站位朝向：游戏内前向为 -Z。原生朝 +Z（多数 glTF/VRM）的模型 yaw=180 才面向 -Z；原生朝 -Z 的 yaw=0。
# 主菜单转台预览相机在 +Z，因此 character_select.gd 会把模型再转 180° 正脸对镜头。
const FACE_GAME := 180.0

const ENTRIES := [
	# ---- 值班（游戏原生） ----
	{"id": "default", "name": "值班医生", "sub": "白大褂 · 默认", "style": "duty", "src": "游戏原生建模", "license": "自带", "file": "", "h": 1.78},
	# ---- 写实（Rocketbox · MIT） ----
	{"id": "rb_med_m", "name": "值班男医生", "sub": "写实 · 白大褂", "style": "real", "src": "Microsoft Rocketbox · Medical_Male_01", "license": "MIT", "file": "rb_med_m/Medical_Male_01.fbx", "h": 1.78, "fit": 0.207, "lift": -0.199, "yaw": FACE_GAME,
		"tex": {"body": "rb_med_m/m152_body_color.jpg", "head": "rb_med_m/m152_head_color.jpg", "opacity": "rb_med_m/m152_opacity_color.png"}},
	{"id": "rb_med_f", "name": "值班女护士", "sub": "写实 · 护士服听诊器", "style": "real", "src": "Microsoft Rocketbox · Medical_Female_02", "license": "MIT", "file": "rb_med_f/Medical_Female_02.fbx", "h": 1.66, "fit": 0.199, "lift": -0.127, "yaw": FACE_GAME,
		"tex": {"body": "rb_med_f/f153_body_color.jpg", "head": "rb_med_f/f153_head_color.jpg", "opacity": "rb_med_f/f153_opacity_color.png", "stetoskop": "rb_med_f/f153_stetoskop_color.jpg"}},
	{"id": "rb_security", "name": "夜班保安", "sub": "写实 · 保安制服", "style": "real", "src": "Microsoft Rocketbox · Security_Male_01", "license": "MIT", "file": "rb_security/Security_Male_01.fbx", "h": 1.80, "fit": 0.197, "lift": -0.204, "yaw": FACE_GAME,
		"tex": {"body": "rb_security/m171_body_color.jpg", "head": "rb_security/m171_head_color.jpg", "equip": "rb_security/m171_equipment_color.jpg"}},
	{"id": "m_zombie_man", "name": "写实丧尸", "sub": "写实 · 感染职员", "style": "real", "src": "mint.gg · Realistic Zombie Man", "license": "CC0", "file": "m_zombie_man/m_zombie_man.glb", "h": 1.76, "yaw": FACE_GAME},
	{"id": "m_zombie_woman", "name": "丧尸女患者", "sub": "写实 · 病号服", "style": "real", "src": "mint.gg · Zombie Woman", "license": "CC0", "file": "m_zombie_woman/m_zombie_woman.glb", "h": 1.66, "yaw": FACE_GAME},
	# ---- 动漫 ----
	{"id": "shino", "name": "千驮谷筱", "sub": "动漫 · 水手服 VRM", "style": "anime", "src": "VRoid 官方样例 Sendagaya Shino", "license": "CC0", "file": "shino/shino.glb", "h": 1.56, "yaw": 0.0},
	{"id": "m_anime_ghost", "name": "幽灵少女", "sub": "动漫 · 幽灵", "style": "anime", "src": "mint.gg · Anime Ghost Girl", "license": "CC0", "file": "m_anime_ghost/m_anime_ghost.glb", "h": 1.62, "yaw": FACE_GAME},
	{"id": "m_anime_vampire", "name": "吸血鬼少女", "sub": "动漫 · 夜行种", "style": "anime", "src": "mint.gg · Anime Vampire Girl", "license": "CC0", "file": "m_anime_vampire/m_anime_vampire.glb", "h": 1.62, "yaw": FACE_GAME},
	{"id": "m_anime_demon", "name": "恶魔少女", "sub": "动漫 · 小恶魔", "style": "anime", "src": "mint.gg · Anime Demon Girl", "license": "CC0", "file": "m_anime_demon/m_anime_demon.glb", "h": 1.62, "yaw": FACE_GAME},
	# ---- 恐怖 ----
	{"id": "m_white_dress", "name": "白裙女鬼", "sub": "恐怖 · 长发白裙", "style": "horror", "src": "mint.gg · Ghost Woman in White Dress", "license": "CC0", "file": "m_white_dress/m_white_dress.glb", "h": 1.66, "yaw": FACE_GAME},
	{"id": "m_ghost", "name": "游魂", "sub": "恐怖 · 破衣幽魂", "style": "horror", "src": "mint.gg · Ghost Character", "license": "CC0", "file": "m_ghost/m_ghost.glb", "h": 1.72, "yaw": FACE_GAME},
	{"id": "m_reaper", "name": "死神", "sub": "恐怖 · 黑袍斗篷", "style": "horror", "src": "mint.gg · Grim Reaper", "license": "CC0", "file": "m_reaper/m_reaper.glb", "h": 1.88, "yaw": FACE_GAME},
	{"id": "m_necro", "name": "兜帽死灵法师", "sub": "恐怖 · 骨科亡灵", "style": "horror", "src": "mint.gg · Hooded Necromancer", "license": "CC0", "file": "m_necro/m_necro.glb", "h": 1.80, "yaw": FACE_GAME},
	{"id": "m_doll", "name": "鬼瓷娃娃", "sub": "恐怖 · 瓷偶", "style": "horror", "src": "mint.gg · Creepy Porcelain Doll", "license": "CC0", "file": "m_doll/m_doll.glb", "h": 1.25, "yaw": FACE_GAME},
	{"id": "m_skeleton", "name": "万圣骷髅", "sub": "恐怖 · 骨架", "style": "horror", "src": "mint.gg · Halloween Skeleton", "license": "CC0", "file": "m_skeleton/m_skeleton.glb", "h": 1.78, "yaw": 0.0},
	# ---- 方块（Vuena · CC0，带动作） ----
	{"id": "vu_ghost", "name": "方块幽灵", "sub": "方块 · 飘浮", "style": "blocky", "src": "Vuena CC0 Starter · monster_03_ghost", "license": "CC0", "file": "vu_ghost/vu_ghost.glb", "h": 1.55, "lift": -0.05, "yaw": FACE_GAME},
	{"id": "vu_skeleton", "name": "方块骷髅", "sub": "方块 · 持剑", "style": "blocky", "src": "Vuena CC0 Starter · monster_10_skeleton", "license": "CC0", "file": "vu_skeleton/vu_skeleton.glb", "h": 1.60, "yaw": 0.0},
	{"id": "vu_pumpkin", "name": "南瓜头", "sub": "方块 · 南瓜灯", "style": "blocky", "src": "Vuena CC0 Starter · monster_01_pumpkinhead", "license": "CC0", "file": "vu_pumpkin/vu_pumpkin.glb", "h": 1.70, "yaw": FACE_GAME},
	{"id": "vu_blocky_zombie", "name": "方块丧尸", "sub": "方块 · 丧尸", "style": "blocky", "src": "Vuena CC0 Starter · blocky_09_zombie", "license": "CC0", "file": "vu_blocky_zombie/vu_blocky_zombie.glb", "h": 1.70, "yaw": FACE_GAME},
	# ---- 低模（KayKit · CC0，带动作） ----
	{"id": "kk_warrior", "name": "骷髅战士", "sub": "低模 · 持斧", "style": "lowpoly", "src": "KayKit Character Pack: Skeletons", "license": "CC0", "file": "kk_warrior/kk_warrior.glb", "h": 1.58, "fit": 0.851, "yaw": FACE_GAME},
	{"id": "kk_rogue", "name": "骷髅盗贼", "sub": "低模 · 双匕", "style": "lowpoly", "src": "KayKit Character Pack: Skeletons", "license": "CC0", "file": "kk_rogue/kk_rogue.glb", "h": 1.55, "fit": 1.444, "lift": -0.772, "yaw": FACE_GAME},
	{"id": "kk_mage", "name": "骷髅法师", "sub": "低模 · 法杖", "style": "lowpoly", "src": "KayKit Character Pack: Skeletons", "license": "CC0", "file": "kk_mage/kk_mage.glb", "h": 1.55, "lift": -0.254, "yaw": FACE_GAME},
	{"id": "kk_minion", "name": "骷髅小兵", "sub": "低模 · 小个子", "style": "lowpoly", "src": "KayKit Character Pack: Skeletons", "license": "CC0", "file": "kk_minion/kk_minion.glb", "h": 1.40, "fit": 1.02, "yaw": 0.0},
	{"id": "kka_knight", "name": "冒险者 · 骑士", "sub": "低模 · 板甲", "style": "lowpoly", "src": "KayKit Character Pack: Adventurers", "license": "CC0", "file": "kka_knight/kka_knight.glb", "h": 1.62, "fit": 1.418, "lift": -0.758, "yaw": FACE_GAME},
	{"id": "kka_rogue", "name": "冒险者 · 兜帽盗贼", "sub": "低模 · 兜帽", "style": "lowpoly", "src": "KayKit Character Pack: Adventurers", "license": "CC0", "file": "kka_rogue/kka_rogue.glb", "h": 1.58, "fit": 1.28, "lift": -0.433, "yaw": FACE_GAME},
]

static var _loaded := false
static var _cur := DEFAULT_ID
static var _tp := false
static var _mat_cache := {}

static func entries() -> Array:
	return ENTRIES

static func find(id: String) -> Dictionary:
	for e in ENTRIES:
		if str(e.id) == id:
			return e
	return {}

static func style_label(style: String) -> String:
	return str(STYLE_NAME.get(style, "其他"))

static func index_of(id: String) -> int:
	for i in ENTRIES.size():
		if str(ENTRIES[i].id) == id:
			return i
	return 0

# ---------------- persistence ----------------

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		var id := str(cfg.get_value("character", "id", DEFAULT_ID))
		_cur = id if not find(id).is_empty() else DEFAULT_ID
		_tp = bool(cfg.get_value("character", "third_person", false))

static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("character", "id", _cur)
	cfg.set_value("character", "third_person", _tp)
	cfg.save(CFG_PATH)

static func current_id() -> String:
	_ensure()
	return _cur

static func set_current(id: String) -> bool:
	_ensure()
	if find(id).is_empty():
		return false
	_cur = id
	_save()
	return true

static func current() -> Dictionary:
	return find(current_id())

static func third_person() -> bool:
	_ensure()
	return _tp

static func set_third_person(on: bool) -> void:
	_ensure()
	_tp = on
	_save()

# ---------------- helpers ----------------

static func thumb_path(id: String) -> String:
	var p := THUMB_DIR + id + ".png"
	return p if ResourceLoader.exists(p) else ""

static func _resolve(rel: String) -> String:
	if rel.begins_with("res://") or rel.begins_with("user://"):
		return rel
	return DIR + rel

static func _mat_for(rel: String) -> StandardMaterial3D:
	if _mat_cache.has(rel):
		return _mat_cache[rel]
	var path := _resolve(rel)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1)
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path) as Texture2D
	m.roughness = 0.86
	m.metallic_specular = 0.25
	if rel.to_lower().contains("opacity"):
		# Rocketbox 的睫毛 / 发片：1-bit 透明裁剪，双面渲染。
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.32
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.95
		m.metallic_specular = 0.05
	_mat_cache[rel] = m
	return m

static func _collect_aabb(node: Node, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var ab: AABB = xf * mi.mesh.get_aabb()
			if acc.is_empty():
				acc.append(ab)
			else:
				acc[0] = (acc[0] as AABB).merge(ab)
	for c in node.get_children():
		if c is Node3D:
			_collect_aabb(c, xf * (c as Node3D).transform, acc)
		else:
			_collect_aabb(c, xf, acc)

## 实例化一个人物模型：返回的根节点原点在脚底、居中、面朝 -Z（游戏前向），高度 = entry.h。
## 失败返回 null（调用方需回退到默认外观）。
static func make_model(id: String, parent: Node3D, opts: Dictionary = {}) -> Node3D:
	var e := find(id)
	if e.is_empty() or str(e.get("file", "")) == "":
		return null
	var path := _resolve(str(e.file))
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var raw := ps.instantiate() as Node3D
	if raw == null:
		return null
	var wrap := Node3D.new()
	wrap.name = "Model_" + id
	wrap.add_child(raw)
	# 先算朝向修正：FBX 的 Z-up 躺倒（rotx）+ 朝向（yaw）。
	var basis := Basis.from_euler(Vector3(deg_to_rad(float(e.get("rotx", 0.0))), 0.0, deg_to_rad(float(e.get("rotz", 0.0)))))
	if float(e.get("yaw", 0.0)) != 0.0:
		basis = Basis(Vector3.UP, deg_to_rad(float(e.get("yaw", 0.0)))) * basis
	raw.transform = Transform3D(basis, Vector3.ZERO)
	# 在未入树的局部空间量 AABB（不依赖场景树）。
	var acc: Array = []
	_collect_aabb(raw, raw.transform, acc)
	if acc.is_empty():
		wrap.free()
		return null
	var box: AABB = acc[0]
	if box.size.y < 0.001:
		wrap.free()
		return null
	# fit / lift 为离线校准值（tools/chars/calibrate.gd 量实际渲染轮廓后写回）：
	# 含武器或姿态抬升的模型用 fit 把“可见身高”拉回 h，lift 把悬空的脚落回地面。
	var s: float = float(e.get("h", 1.7)) / box.size.y * float(e.get("fit", 1.0))
	var ctr := box.get_center()
	wrap.scale = Vector3.ONE * s
	wrap.position = Vector3(-ctr.x * s, -box.position.y * s + float(e.get("lift", 0.0)), -ctr.z * s)
	parent.add_child(wrap)
	_tune(wrap, e, opts)
	wrap.set_meta("char_id", id)
	return wrap

static func _tune(wrap: Node3D, e: Dictionary, opts: Dictionary) -> void:
	var fp: bool = bool(opts.get("fp", false))
	var tex: Dictionary = e.get("tex", {})
	for c in wrap.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.extra_cull_margin = 1.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if fp else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh == null:
			continue
		if not tex.is_empty():
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				var nm := ""
				if mat != null:
					nm = (str(mat.resource_name) + " " + str(mat.resource_path)).to_lower()
				var override: String = ""
				for key in tex:
					if nm.contains(str(key)):
						override = str(tex[key])
						break
				if override != "":
					mi.set_surface_override_material(si, _mat_for(override))
		if fp:
			# 第一人称（低头看身体）时用近平面裁切，防止衣袖糊住镜头。
			pass
