extends CharacterBody3D
class_name PlayerController

const VS = preload("res://scripts/visual_settings.gd")
const AudioGen = preload("res://scripts/audio_gen.gd")

const WALK_SPEED := 3.0
const SPRINT_SPEED := 4.6
const CROUCH_SPEED := 1.7
const MOUSE_SENS := 0.0026
const JUMP_SPEED:=4.05
const GRAVITY:=19.8
const HEAD_HEIGHT:=1.82
var lift_speed:=0.0
var airborne:=false
var landing:=0.0
const EYE_Y := 1.66
const CROUCH_Y := 1.15
const COLLISION_RADIUS := 0.30
const COLLISION_STEP := 0.18
const FOOTPRINT_SAMPLES := [
	Vector2.ZERO,
	Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
	Vector2(0.7071068, 0.7071068), Vector2(-0.7071068, 0.7071068),
	Vector2(0.7071068, -0.7071068), Vector2(-0.7071068, -0.7071068),
]

@onready var camera: Camera3D = $Camera3D

var world: Node3D
var audio: AudioGen
var yaw: float = 0.0
var pitch: float = 0.0
var step_timer: float = 0.0
var flash_on: bool = false
var input_enabled: bool = false
var joy_move: Vector2 = Vector2.ZERO
var phone:=preload("res://scripts/touch_deck.gd").wanted()
var joy_run:=false
var joy_active: bool = false
var crouching: bool = false

# 平滑移动
var vel_smooth: Vector2 = Vector2.ZERO
var bob_phase: float = 0.0
var bob_amp: float = 0.0
var view_roll: float = 0.0
# 第一人称身体
signal flash_changed(on: bool)
var hand_view: SubViewport
var switch_cap: MeshInstance3D
var indicator: StandardMaterial3D
var twill := ShaderMaterial.new()
var wrist_detail: Node3D
var palm := MeshInstance3D.new()
var grip_detail: MeshInstance3D
var cuff_mesh: MeshInstance3D
var suede:=ShaderMaterial.new()
var press_elapsed:=1.0
var use_elapsed:=1.0
var arm_lag:=Vector2.ZERO
var kick:=0.0
var arm_r: Node3D
var hand_eye: Camera3D
# 1.30 P1-1：按皮肤体型/袖口差异配置的握点、手电偏移与伸手幅度。
var fit_base := Vector3(0.302,-0.242,-0.535)
var fit_arm := Vector3(0.302,-0.242,-0.535)
var fit_yaw := 0.26
var fit_scale := 0.69
var fit_flash := Vector3(0.035,-0.045,-0.04)
var fit_reach := 1.0
var fit_fov_k := 1.0
var reach_factor := 1.0
var reach_hand: Node3D
var fingers: Array[Node3D] = []
var action_kind := ""
var special_use: Callable
var assist_prompt: Callable
var legs: Node3D
var spill: OmniLight3D
var leg_l: Node3D
var leg_r: Node3D
# 1.18：人物外观（花名册）/ 第一人称手电姿态与步态。1.19 起固定第一人称，不提供第三人称视角。
var body_mount := Node3D.new()
var proc_body: Node3D
var self_actor: CharacterActor = null
var char_id := "default"
var eye_h := EYE_Y
var step_dip := 0.0
var _last_step := 0
var sprint_blend := 0.0
var move01 := 0.0
var _land_hit := 0.0
# 1.14：夜班状态——手电电量、体力、紧张值（夜班心电）。
var battery:=1.0
var stamina:=1.0
var exhausted:=false
var tension:=0.0

func _ready() -> void:
	camera.rotation_order = EulerOrder.EULER_ORDER_YXZ
	camera.position = Vector3(0, EYE_Y, 0)
	_build_body()

const B = preload("res://scripts/builder.gd")

# 手持物有独立深度缓冲；光束依然由医院场景中的相机发出。
func _build_body() -> void:
	hand_view = SubViewport.new()
	hand_view.size = Vector2i(832,468) if phone else Vector2i(1280,720)
	hand_view.own_world_3d = true
	hand_view.transparent_bg = true
	hand_view.msaa_3d = Viewport.MSAA_DISABLED if phone else Viewport.MSAA_2X
	hand_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(hand_view)
	var eye := Camera3D.new()
	eye.fov = 60
	eye.near = 0.015
	hand_eye = eye
	hand_view.add_child(eye)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -35, 0)
	key.light_color = Color("e6d6bd")
	key.light_energy = 0.26
	hand_view.add_child(key)
	B.light(eye, Vector3(0.57,0.07,-0.84),Color("a9d5e0"),0.20,1.4)
	arm_r = Node3D.new()
	eye.add_child(arm_r)
	arm_r.position = Vector3(0.302,-0.242,-0.535)
	arm_r.rotation.y = 0.33
	var cloth := B.m("coat",Color("637c78"))
	var seam := B.m("hem",Color("b2bab0"))
	var grip:=preload("res://scripts/pbr.gd").get_mat("painted_metal",Vector2(1.42,0.8),Color("303834")).duplicate() as StandardMaterial3D
	var steel:=preload("res://scripts/pbr.gd").get_mat("metal",Vector2(1.45,0.77),Color("818882")).duplicate() as StandardMaterial3D
	var brass := B.m("brass",Color("bd8542"),0.39,0.42)
	grip.albedo_texture=null
	grip.metallic=0.32
	grip.roughness=0.72
	steel.metallic=0.43
	steel.metallic_texture=null
	var axis := Vector3(PI/2,0,0)
	arm_r.scale=Vector3.ONE*0.69
	# 袖管向屏幕右下延伸，收口处有两道缝边。
	var sleeve := Node3D.new()
	arm_r.add_child(sleeve)
	sleeve.position = Vector3(0.041,-0.061,0.115)
	sleeve.rotation = Vector3(0.49,0.18,0)
	var cuff:=MeshInstance3D.new()
	cuff.mesh=preload("res://assets/models/storm_cuff.res")
	cuff_mesh = cuff
	twill.shader=preload("res://scripts/tailored.gdshader")
	cuff.material_override=twill
	sleeve.add_child(cuff)
	# 一体曲面握持网格，内侧按筒身半径留空。
	palm.mesh = preload("res://assets/models/patrol_grip.res")
	suede.shader=preload("res://scripts/suede.gdshader")
	palm.material_override=suede
	arm_r.add_child(palm)
	# The wrist stays within the cuff; the switch and key light are outside the thumb.
	var binding:=B.m("wrist_rib",Color("463b2c"),0.84)
	var knit:=B.cyl(sleeve,0.046,0.035,Vector3(0,0,-0.009),binding,36,axis)
	(knit.mesh as CylinderMesh).top_radius=0.042
	for z in [-0.021,-0.015,-0.009,-0.003]:
		B.torus(sleeve,0.044,0.0013,Vector3(0,0,z),binding,axis)
	B.cyl(sleeve,0.058,0.003,Vector3.ZERO,binding,36,axis)
	for i in 24:
		var p := Vector3(0.033*cos(i*TAU/24),0.033*sin(i*TAU/24),0.077)
		B.cyl(arm_r,0.0028,0.004,p,steel,8,axis)
	B.cyl(arm_r,0.027,0.005,Vector3(0,0,0.077),grip,32,axis)
	B.cyl(arm_r,0.019,0.006,Vector3(0,0,0.079),steel,32,axis)
	B.cyl(arm_r,0.038,0.211,Vector3(0,0,-0.0365),grip,32,axis)
	for i in 6:
		B.cyl(arm_r,0.04,0.005,Vector3(0,0,-0.066-i*0.011),steel,32,axis)
	var head := B.cyl(arm_r,0.058,0.054,Vector3(0,0,-0.155),steel,32,axis)
	(head.mesh as CylinderMesh).top_radius = 0.041
	for ring in [[0.070,0.039,0.012,steel],[-0.126,0.043,0.008,brass],[-0.19,0.059,0.034,grip],[-0.21,0.061,0.009,brass]]:
		B.cyl(arm_r,ring[1],ring[2],Vector3(0,0,ring[0]),ring[3],32,axis)
	B.cyl(arm_r,0.016,0.01,Vector3(0,0.038,-0.039),steel,24)
	indicator = B.m("torch_switch",Color("c0592c"),0.5,0.1,null,Color("ffad41"),0)
	switch_cap = B.cyl(arm_r,0.012,0.008,Vector3(0,0.045,-0.039),indicator,24)
	var flash := world_flashlight()
	flash.position = Vector3(0.035,-0.045,-0.04)
	flash.shadow_enabled = true
	# 1.12：手电加宽光锥、放缓衰减、拉长射程，角落与墙面不再照不亮。
	flash.spot_range=26.0 if phone else 30.0
	flash.spot_attenuation=0.62
	flash.spot_angle_attenuation = 0.72
	flash.spot_angle=37.0
	flash.light_color=Color("ffe0b0")
	# 手电体积光：Forward+ 下在雾里成柱；手机端无体积雾，仅保留强度光斑。
	flash.light_volumetric_fog_energy=0.78
	flash.light_specular=0.85
	# 贴身手电溢光：镜头脚边与近处墙面留一点柔和的暖光，画面边缘不再死黑。
	spill = OmniLight3D.new()
	spill.name = "FlashSpill"
	spill.light_color = Color("ffd9a8")
	spill.light_energy = 0.0
	spill.omni_range = 3.6 if not phone else 3.0
	spill.omni_attenuation = 1.5
	spill.light_specular = 0.05
	spill.shadow_enabled = false
	add_child(spill)
	spill.position = Vector3(0.0, 1.42, -0.22)
	spill.visible = false
	set_flash(false)

	# 腿跟随身体朝向而非相机俯仰，脚底固定在地面上。
	legs = Node3D.new()
	add_child(legs)
	legs.add_child(body_mount)
	proc_body = Node3D.new()
	proc_body.name = "ProceduralBody"
	legs.add_child(proc_body)
	var pants := B.m("pants",Color("40545a"))
	# 相机向下时只看见外套的前襟，布片上端收向身后，不用封口圆筒。
	var coat_mesh:=SurfaceTool.new()
	coat_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 17:
		var t:=j/16.0
		for i in 41:
			var u:=(i-20)/20.0
			var x:=u*(0.226-0.033*t)
			var y:=0.857+t*0.615+0.027*absf(u)
			var z:=-0.068+0.205*t+u*u*0.083+0.006*sin(15*u+2*t)
			if u>0:z-=0.008
			coat_mesh.add_vertex(Vector3(x,y,z))
			if i*j>0:
				var k:=j*41+i
				for idx in [k-42,k-41,k,k-42,k,k-1]:coat_mesh.add_index(idx)
	coat_mesh.generate_normals()
	var front:=MeshInstance3D.new()
	front.mesh=coat_mesh.commit()
	front.material_override=cloth
	proc_body.add_child(front)
	for i in 4:
		var t:=0.13+i*0.19
		B.cyl(proc_body,0.012,0.006,Vector3(0.014,0.857+t*0.615,-0.078+0.205*t),seam,18,axis)
	B.tube(proc_body,0.002,Vector3(0,0.857,-0.076),Vector3(0,1.472,0.129),seam)
	B.light(proc_body,Vector3(0,0.96,-0.29),Color("bdd6dc"),0.047,0.69)
	var shoe := B.m("shoe",Color("201f1c"))
	for side in [-1,1]:
		var leg := Node3D.new()
		proc_body.add_child(leg)
		leg.position.x = side*0.11
		if side == -1: leg_l = leg
		else: leg_r = leg
		var shin:=B.cyl(leg,0.064,0.41,Vector3(0,0.303,0),pants,28)
		(shin.mesh as CylinderMesh).top_radius=0.087
		for i in 4:
			B.sph(leg,1,Vector3(0,0.14+i*0.021,0),pants,Vector3(0.073,0.023,0.078)).rotation.z=0.12*sin(i*1.8)
		B.sph(leg,1,Vector3(0,0.52,-0.008),pants,Vector3(0.089,0.111,0.096))
		var thigh:=B.cyl(leg,0.088,0.44,Vector3(0,0.738,0.071),pants,32)
		(thigh.mesh as CylinderMesh).top_radius=0.109
		thigh.rotation.x=0.30
		B.sph(leg,1,Vector3(0,0.96,0.136),pants,Vector3(0.107,0.125,0.133))
		var sole:=B.m("boot_sole",Color("141614"),0.89)
		B.sph(leg,1,Vector3(0,0.027,-0.054),sole,Vector3(0.078,0.027,0.153))
		B.sph(leg,1,Vector3(0,0.062,-0.056),shoe,Vector3(0.074,0.054,0.148))
		B.sph(leg,1,Vector3(0,0.10,-0.012),shoe,Vector3(0.071,0.085,0.089))
		for i in 4:
			B.tube(leg,0.003,Vector3(-0.032,0.146-i*0.009,-0.068-i*0.012),Vector3(0.032,0.146-i*0.009,-0.068-i*0.012),sole,8)
	# 低头看地时第一人称自己的身体会挡住手电，在地面投下一大片阴影：
	# 自己的身体不参与手电投影。
	for body_mi in legs.find_children("*","MeshInstance3D",true,false):
		body_mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func world_flashlight() -> SpotLight3D:
	return get_node_or_null("Camera3D/SpotLight3D") as SpotLight3D

func setup(w: Node3D, a: AudioGen) -> void:
	world = w
	audio = a
	set_character(CharacterRoster.current_id())
	_apply_view_mode(false)

# 袖口、手套与护腕按服装区分，手电握持点、按键和拇指动作共享。
const OUTFITS := {
	"rb_med_m":["e8e6da","c5b092"], "rb_med_f":["ecf5f6","9bd4d7"], "rb_security":["293040","303136"],
	"m_zombie_man":["91725a","868875"], "m_zombie_woman":["c6c4b1","868778"],
	"shino":["30314d","ebc5ae"], "m_anime_ghost":["c7e5f4","c6ebef"],
	"m_anime_vampire":["801c39","eccbd1"], "m_anime_demon":["772033","a42c39"],
	"m_white_dress":["e1e3dc","bdc6bf"], "m_ghost":["d1dfed","e4eef6"],
	"m_reaper":["292736","c4b6a0"], "m_necro":["563760","808276"],
	"m_doll":["891f32","ecd4c3"], "m_skeleton":["c5b790","dfceac"],
	"vu_ghost":["dce4ef","e1edff"], "vu_skeleton":["363440","eee8dc"],
	"vu_pumpkin":["854b26","ee963d"], "vu_blocky_zombie":["556c89","89a858"],
	"kk_warrior":["714333","d8c18f"], "kk_rogue":["6a2030","d9c49e"],
	"kk_mage":["852547","ebd4b6"], "kk_minion":["ac6044","d9b999"],
	"kka_knight":["7b8a9a","4a515b"], "kka_rogue":["126654","6b452d"]
}

# 1.30 P1-1：按服装风格分组的握点与幅度。yaw 是动态机位的收敛基准（原 0.26）。
# 写实/恐怖/方块袖管更粗，手臂略外移、手电略后移；动漫/矮个子更靠近镜头中心。
const HAND_FITS := {
	"duty":    {"arm": Vector3(0.302,-0.242,-0.535), "yaw": 0.26, "scale": 0.69, "flash": Vector3(0.035,-0.045,-0.040), "reach": 1.00},
	"real":    {"arm": Vector3(0.318,-0.250,-0.545), "yaw": 0.24, "scale": 0.71, "flash": Vector3(0.038,-0.048,-0.045), "reach": 1.04},
	"anime":   {"arm": Vector3(0.286,-0.230,-0.520), "yaw": 0.29, "scale": 0.65, "flash": Vector3(0.031,-0.040,-0.036), "reach": 0.92},
	"horror":  {"arm": Vector3(0.310,-0.252,-0.548), "yaw": 0.25, "scale": 0.70, "flash": Vector3(0.037,-0.048,-0.043), "reach": 1.06},
	"blocky":  {"arm": Vector3(0.330,-0.262,-0.560), "yaw": 0.22, "scale": 0.74, "flash": Vector3(0.042,-0.052,-0.048), "reach": 1.10},
	"lowpoly": {"arm": Vector3(0.322,-0.256,-0.552), "yaw": 0.23, "scale": 0.72, "flash": Vector3(0.040,-0.050,-0.046), "reach": 1.08},
}

## 皮肤切换时应用握点，并同步手持层的视野角，保证 60/74/82 度下相对屏幕位置一致。
func _apply_hand_fit(id: String) -> void:
	var e := CharacterRoster.find(id)
	var style := str(e.get("style", "duty"))
	var fit: Dictionary = HAND_FITS.get(style, HAND_FITS["duty"])
	var h: float = clampf(float(e.get("h", 1.78)) / 1.78, 0.72, 1.12)
	var hs := clampf((h - 0.72) / 0.40, 0.0, 1.0)
	fit_base = fit["arm"]
	fit_yaw = float(fit["yaw"])
	fit_scale = float(fit["scale"]) * lerpf(0.93, 1.04, hs)
	fit_flash = fit["flash"]
	fit_reach = float(fit["reach"]) * lerpf(0.90, 1.05, hs)
	arm_r.scale = Vector3.ONE * fit_scale
	var fl := world_flashlight()
	if fl != null: fl.position = fit_flash
	_sync_hand_fov(camera.fov if camera != null else VS.fov)

## 手持层与主相机同 FOV；握点按 tan(fov/2) 比例缩放，避免宽视野下袖口/手指被裁切或穿进脸。
func _sync_hand_fov(fov: float) -> void:
	var f := clampf(fov, 60.0, 82.0)
	if hand_eye != null: hand_eye.fov = f
	fit_fov_k = tan(deg_to_rad(f * 0.5)) / tan(deg_to_rad(30.0))
	fit_arm = fit_base * fit_fov_k
	# 伸手幅度上限：宽视野 + 大体型叠加时手不会伸进墙里或越出画面。
	reach_factor = clampf(fit_reach * fit_fov_k, 0.75, 1.45)

func _build_reach_hand(id: String, style: String, skin: Material) -> void:
	if reach_hand != null: reach_hand.queue_free()
	fingers.clear()
	reach_hand = Node3D.new()
	arm_r.get_parent().add_child(reach_hand)
	reach_hand.hide()
	var block := style == "blocky"
	var bone := id == "m_skeleton" or id.begins_with("kk_") or id == "m_reaper"
	var width := 0.051 if style == "real" else 0.046
	var sleeve := MeshInstance3D.new()
	sleeve.mesh = cuff_mesh.mesh
	sleeve.material_override = twill
	reach_hand.add_child(sleeve)
	sleeve.position.z = 0.048
	B.cyl(reach_hand, width * 0.83, 0.098, Vector3.ZERO, skin, 12, Vector3(PI/2,0,0))
	if block:
		B.box(reach_hand,Vector3(0.106,0.068,0.127),Vector3(0,0,-0.077),skin)
	else:
		B.sph(reach_hand,1,Vector3(0,0,-0.068),skin,Vector3(width,0.024,0.066))
	for i in 5:
		var finger := Node3D.new()
		reach_hand.add_child(finger)
		fingers.append(finger)
		finger.position = Vector3((i - 1.5) * 0.022,0,-0.111) if i < 4 else Vector3(0.036,-0.009,-0.055)
		finger.rotation.y = (1.5 - i) * 0.065 if i < 4 else -0.68
		var length: float = [0.061,0.076,0.085,0.078,0.058][i]
		if block:
			B.box(finger,Vector3(0.021,0.029,length),Vector3(0,0,-length/2),skin)
		else:
			B.tube(finger,0.006 if bone else 0.011,Vector3.ZERO,Vector3(0,0,-length*0.62),skin,8)
			B.sph(finger,0.010,Vector3(0,0,-length*0.62),skin)
			B.tube(finger,0.006 if bone else 0.009,Vector3(0,0,-length*0.62),Vector3(0,-0.012,-length),skin,8)

func _process(delta: float) -> void:
	if reach_hand == null: return
	# 阅读界面会锁住移动，伸手动画仍需自然收回。
	use_elapsed = minf(1.0, use_elapsed + delta / 0.56)
	reach_hand.visible = use_elapsed < 1.0 and action_kind != ""
	if not reach_hand.visible: return
	var t := sin(use_elapsed * PI)
	var grab := action_kind in ["key","door","doc"]
	reach_hand.position = Vector3(-0.31 + t * 0.19, -0.44 + t * 0.335, -0.24 - t * 0.27) * reach_factor
	reach_hand.rotation = Vector3(0.67 - t * 0.34,-0.42,t * (-0.92 if action_kind == "door" else -0.25))
	for i in fingers.size():
		var bend := 1.22 if grab else (0.0 if i == 3 else 0.86)
		fingers[i].rotation.x = -bend * smoothstep(0.26,0.56,use_elapsed)

func _dress_hands(id: String) -> void:
	var colors: Array = OUTFITS.get(CharacterRoster.model_id(id), ["637c78","584637"])
	twill.set_shader_parameter("fabric", Color(colors[0]))
	suede.set_shader_parameter("leather", Color(colors[1]))
	if wrist_detail != null: wrist_detail.queue_free()
	wrist_detail = Node3D.new()
	cuff_mesh.add_child(wrist_detail)
	var style := str(CharacterRoster.find(id).get("style", "duty"))
	var trim := B.m("trim", Color(colors[1]), 0.65)
	var axis := Vector3(PI/2, 0, 0)
	_fit_grip(id, style, trim)
	_build_reach_hand(id, style, trim)
	_apply_hand_fit(id)
	if style == "blocky":
		B.box(wrist_detail, Vector3(0.121,0.121,0.110), Vector3(0,0,0.058), B.m("block", Color(colors[0])))
	elif style == "lowpoly" or id == "rb_security":
		var metal := B.m("guard", Color("977343"), 0.42, 0.58)
		B.cyl(wrist_detail, 0.064, 0.053, Vector3(0,0,0.036), metal, 10, axis)
		for i in 8:
			var a := i * TAU / 8.0
			B.sph(wrist_detail, 0.004, Vector3(0.062*cos(a),0.062*sin(a),0.037), trim)
	elif style != "duty":
		for z in [0.014,0.026]:
			B.torus(wrist_detail, 0.059, 0.0025, Vector3(0,0,z), trim, axis)

# 骨指和方块手沿筒身弯曲。合并为一张网格，避免每个指节增加一次绘制。
func _fit_grip(id: String, style: String, mat: Material) -> void:
	if grip_detail != null:
		grip_detail.queue_free()
		grip_detail = null
	var bone := id == "m_skeleton" or id.begins_with("kk_") or id == "m_reaper"
	palm.visible = not bone and style != "blocky"
	if palm.visible: return
	var parts := Node3D.new()
	if bone:
		for i in 4:
			var z := -0.028 + i * 0.022
			var prev := Vector3(0.033, -0.058, 0.08)
			for v in [Vector2(0.041,-0.032),Vector2(0.012,-0.049),Vector2(-0.029,-0.041),Vector2(-0.05,-0.009),Vector2(-0.045,0.018)]:
				var tip := Vector3(v.x, v.y, z)
				B.tube(parts, 0.0065, prev, tip, mat, 8)
				B.sph(parts, 0.0086, tip, mat)
				prev = tip
		B.tube(parts,0.010,Vector3(0.033,-0.058,0.08),Vector3(0.051,0.032,0.024),mat)
		B.tube(parts,0.010,Vector3(0.051,0.032,0.024),Vector3(0.016,0.045,-0.024),mat)
	else:
		B.box(parts,Vector3(0.095,0.035,0.095),Vector3(0,-0.049,0.012),mat)
		B.box(parts,Vector3(0.035,0.078,0.095),Vector3(0.047,-0.012,0.012),mat)
		B.box(parts,Vector3(0.036,0.042,0.074),Vector3(0.027,0.032,0.011),mat)
		for z in [-0.023,0.006,0.035]:
			B.box(parts,Vector3(0.031,0.068,0.026),Vector3(-0.046,-0.017,z),mat)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts.get_children():
		surface.append_from(part.mesh, 0, part.transform)
	parts.free()
	grip_detail = MeshInstance3D.new()
	grip_detail.mesh = surface.commit()
	grip_detail.material_override = mat
	arm_r.add_child(grip_detail)

func set_character(id: String) -> void:
	char_id = id
	_dress_hands(id)
	if self_actor != null and is_instance_valid(self_actor):
		self_actor.queue_free()
	self_actor = null
	var e := CharacterRoster.find(id)
	if not e.is_empty():
		var a := CharacterActor.new()
		a.name = "SelfBody"
		# 与相机共用脚底中心，上身稍后移，避免从领口向下看到模型内壁。
		body_mount.scale = Vector3.ONE * (1.80 / float(e.h))
		var short_body: bool = e.style == "lowpoly" or e.style == "blocky"
		body_mount.rotation.x = 0.55 if short_body else 0.23
		body_mount.position.z = -0.12 if short_body else -0.085
		body_mount.add_child(a)
		if a.setup(id, {"fp": true}) and a.has_head_bone():
			self_actor = a
			a.set_motion(false)
		else:
			a.queue_free()
	_apply_view_mode(false)

func _has_fp_body() -> bool:
	return self_actor != null and is_instance_valid(self_actor) and self_actor.has_head_bone()

## 固定第一人称：隐藏自己的头部、身体不投阴影（避免糊住地面）。
func _apply_view_mode(_immediate: bool = false) -> void:
	if self_actor != null and is_instance_valid(self_actor):
		self_actor.set_head_hidden(true)
		self_actor.set_shadows(false)
		self_actor.visible = true
	if proc_body != null:
		proc_body.visible = not _has_fp_body()

func spawn(pos: Vector3, look_yaw: float) -> void:
	global_position = Vector3(pos.x, 0, pos.z)
	lift_speed=0.0
	landing=0.0
	airborne=false
	camera.position=Vector3.UP*EYE_Y
	yaw = look_yaw
	pitch = 0.0
	arm_lag=Vector2.ZERO
	kick=0.0
	press_elapsed=1.0
	use_elapsed=1.0
	suede.set_shader_parameter("press",0.0)
	crouching=false
	bob_amp=0
	view_roll=0
	vel_smooth = Vector2.ZERO
	bob_phase = 0.0
	camera.rotation = Vector3(pitch, yaw, 0)
	step_timer = 0.0
	eye_h = EYE_Y
	step_dip = 0.0
	_last_step = 0
	sprint_blend = 0.0
	move01 = 0.0
	camera.fov = VS.fov
	_sync_hand_fov(camera.fov)
	# 1.14：每次出生/切章回到满电、满体力、平静。
	battery=1.0
	stamina=1.0
	exhausted=false
	tension=0.0
	if audio!=null:audio.set_heartbeat(0.0)
	call_deferred("mouse_capture")

# 1.14：受惊/被追时由 main 直接加紧张值（0~1）。
func add_tension(v: float) -> void:
	tension = clampf(tension + v, 0.0, 1.0)

func mouse_capture() -> void:
	if not phone:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func release_mouse() -> void:
	if not phone:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _position_is_blocked(test_pos: Vector3) -> bool:
	if world == null:
		return true
	for sample: Vector2 in FOOTPRINT_SAMPLES:
		if world.is_blocked(test_pos.x + sample.x * COLLISION_RADIUS, test_pos.z + sample.y * COLLISION_RADIUS,test_pos.y):
			return true
	return false

func _move_axis(distance: float, along_x: bool) -> void:
	if absf(distance) < 0.000001:
		return
	# 分段扫掠，避免帧率骤降时一步跨过墙格；碰撞时停止而不是重复加位移。
	var step_count := maxi(1, int(ceil(absf(distance) / COLLISION_STEP)))
	var step := distance / float(step_count)
	for _i in range(step_count):
		var candidate := global_position
		if along_x:
			candidate.x += step
		else:
			candidate.z += step
		if _position_is_blocked(candidate):
			break
		global_position = candidate

func _input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if phone and (event is InputEventMouse or event is InputEventScreenDrag):return
	if event is InputEventKey and event.keycode == KEY_TAB and not event.echo:
		if event.pressed: release_mouse()
		else: mouse_capture()
		get_viewport().set_input_as_handled()
		return
	# 鼠标移动直接转视角（捕获模式下）
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# 过滤鼠标捕获瞬间的跳变（Windows 切换模式会产生巨大相对位移）
		if abs(event.relative.x) > 40.0 or abs(event.relative.y) > 40.0:
			get_viewport().set_input_as_handled()
			return
		arm_lag=(arm_lag+event.relative*0.00041*VS.look_sens).limit_length(0.043)
		yaw -= event.relative.x * MOUSE_SENS * VS.look_sens
		pitch -= event.relative.y * MOUSE_SENS * VS.look_sens * (-1.0 if VS.invert_y else 1.0)
		pitch = clampf(pitch, -1.25, 1.25)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not OS.has_feature("mobile"):
				return
			try_use()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenDrag and not joy_active:slide_look(event.relative)
	if event.is_action_pressed("interact"):try_use()
	elif event.is_action_pressed("flashlight"):set_flash(not flash_on)
	elif event.is_action_pressed("jump"):try_jump()
	elif event.is_action_pressed("crouch"):try_crouch()
	else:return
	get_viewport().set_input_as_handled()

func slide_look(motion:Vector2)->void:
	if not input_enabled:return
	arm_lag=(arm_lag+motion*0.00041*VS.look_sens).limit_length(0.043)
	yaw-=motion.x*0.0052*VS.look_sens
	pitch=clampf(pitch-motion.y*0.0052*VS.look_sens*(-1.0 if VS.invert_y else 1.0),-1.25,1.25)

func try_use()->void:
	if input_enabled and world!=null and not airborne:
		use_elapsed=0.0
		VS.haptic(12)
		var p:=global_position
		var d:=-camera.global_transform.basis.z
		var e:=camera.position.y
		var target: Dictionary = world._focus(p, d, e)
		action_kind = target.get("type", "")
		if action_kind == "item": action_kind = target.ref.kind
		if special_use.is_valid() and special_use.call(target): return
		var net:=get_node_or_null("/root/NetSession")
		if net!=null and bool(net.get("active")):
			net.call("send_interact",p,d,e)
		else:
			world.interact(p,d,e)

func try_jump()->void:
	if input_enabled and world!=null and world.staged.is_empty() and not airborne:
		crouching=false
		airborne=true
		lift_speed=JUMP_SPEED
		step_timer=0

func try_crouch()->void:
	if input_enabled and not airborne and world.staged.is_empty():crouching=not crouching

func _ceiling_limit(pos:Vector3)->float:
	# Doorway lintels have 2.20 m clearance; the feet never leave the horizontal collision solver.
	var cap:=0.72
	for spec in world.DOORWAY_CELLS:
		var dx:=absf(pos.x-world._wx(spec[0]))
		var dz:=absf(pos.z-world._wz(spec[1]))
		if dx<1.92 and dz<0.49:cap=minf(cap,2.195-HEAD_HEIGHT)
	return cap

func _jump_tick(delta:float)->void:
	landing=move_toward(landing,0.0,delta*5)
	if not airborne and global_position.y<=0.0:return
	var support:=0.0
	for offset:Vector2 in FOOTPRINT_SAMPLES:
		support=maxf(support,world.step_height(global_position.x+offset.x*COLLISION_RADIUS,global_position.z+offset.y*COLLISION_RADIUS))
	if not airborne:
		if global_position.y<=support+0.001:return
		airborne=true
		lift_speed=0.0
	var next:=global_position.y+lift_speed*delta-GRAVITY*delta*delta*0.5
	lift_speed-=GRAVITY*delta
	var cap:=_ceiling_limit(global_position)
	if next>=cap:
		next=cap
		lift_speed=minf(0.0,lift_speed)
	global_position.y=maxf(support,next)
	if next>support:return
	airborne=false
	landing=1.0
	lift_speed=0.0
	step_timer=0.0
	if audio!=null:audio.step(true,false,_tile_floor())

func _tile_floor()->bool:
	var cell:Vector2i=world.cell_of(global_position.x,global_position.z)
	return cell.y<5 or (cell.y<9 and (cell.x<7 or cell.x>=16)) or (cell.y>=9 and cell.y<14 and cell.x>=15)

func _physics_process(delta: float) -> void:
	if not input_enabled or world == null:
		return
	# 直接读取按键 + 输入映射双保险
	var f := Input.get_axis("move_back", "move_forward")
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): f += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): f -= 1.0
	var s := Input.get_axis("move_left", "move_right")
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): s += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): s -= 1.0
	var target := Vector2(s, -f) + joy_move
	if not world.staged.is_empty():
		target=Vector2.ZERO
		vel_smooth=Vector2.ZERO
		var anchor:Vector3=world.staged.pos
		match world.staged.id:
			"window":anchor=world.shift.ACTOR+Vector3(0,1.445,0.10)
			"elevator":anchor=Vector3(3.77,1.42,6.68)
		var aim:=anchor-camera.global_position
		var rate:=1.0-exp(-7.0*delta)
		yaw=lerp_angle(yaw,atan2(-aim.x,-aim.z),rate)
		pitch=lerpf(pitch,clampf(asin(aim.normalized().y),-1.25,1.25),rate)
	if target.length() > 1.0:
		target = target.normalized()
	vel_smooth = vel_smooth.lerp(target, clampf(delta * 15.0, 0.0, 1.0))
	if vel_smooth.length() < 0.01:
		vel_smooth = Vector2.ZERO

	var wants_sprint := joy_run or Input.is_key_pressed(KEY_SHIFT)
	# 1.14 体力：奔跑消耗、停下/走路恢复；耗尽后要回到 32% 才能再冲。
	var sprinting := wants_sprint and not exhausted
	if sprinting and not crouching and vel_smooth.length() > 0.05:
		stamina = maxf(0.0, stamina - delta / (6.5 if not phone else 8.5))
		if stamina <= 0.0:
			exhausted = true
			sprinting = false
	else:
		stamina = minf(1.0, stamina + delta / (11.0 if exhausted else 14.0))
		if exhausted and stamina >= 0.32:
			exhausted = false
	var base := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
	var speed: float = base * float(VS.SPEED_SCALE[VS.speed])
	var moving := vel_smooth.length() > 0.05
	move01 = lerpf(move01, (1.0 if sprinting else (0.34 if crouching else 0.6)) if moving else 0.0, clampf(delta * 8.0, 0.0, 1.0))
	sprint_blend = lerpf(sprint_blend, 1.0 if (sprinting and moving and not crouching) else 0.0, clampf(delta * 6.0, 0.0, 1.0))
	step_dip = move_toward(step_dip, 0.0, delta * 5.5)
	if moving:
		var sin_y := sin(yaw)
		var cos_y := cos(yaw)
		var mx := (vel_smooth.x * cos_y + vel_smooth.y * sin_y) * speed * delta
		var mz := (-vel_smooth.x * sin_y + vel_smooth.y * cos_y) * speed * delta
		# 分轴扫掠碰撞；每轴只应用一次实际位移，避免旧逻辑重复移动导致穿墙。
		var before:=global_position
		_move_axis(mx, true)
		_move_axis(mz, false)
		# 1.18：步频与镜头起伏 / 脚步声共用同一相位；sin 到 ±1（腿迈到最远）即落脚。
		var stride_rate := 8.6 if sprinting else (4.9 if crouching else 6.05)
		if vel_smooth.y < -0.2: stride_rate *= 0.82
		bob_phase += delta * stride_rate
		bob_amp = lerpf(bob_amp, 0.027 if sprinting else (0.017 if crouching else 0.023), clampf(delta * 8.0, 0, 1))
		view_roll = lerpf(view_roll, -vel_smooth.x * 0.014, clampf(delta * 6.0, 0, 1))
		if not airborne and global_position.distance_squared_to(before)>0.000001:
			var step_index := int(floor((bob_phase - PI * 0.5) / PI))
			if step_index != _last_step:
				_last_step = step_index
				step_dip = 1.0
				if audio!=null:audio.step(sprinting,crouching,_tile_floor())
	else:
		bob_amp = lerpf(bob_amp, 0.0, clampf(delta * 6.0, 0, 1))
		view_roll = lerpf(view_roll, 0.0, clampf(delta * 6.0, 0, 1))
		_last_step = int(floor((bob_phase - PI * 0.5) / PI))

	_jump_tick(delta)
	_tick_vitals(delta)
	# 呼吸 + 步伐起伏
	var now := float(Time.get_ticks_msec()) * 0.001
	var breathe := sin(now * 1.6) * 0.008
	var land_bounce := sin(PI * clampf(landing, 0.0, 1.0))
	var bob_y := 0.0 if airborne else (-0.5 * cos(bob_phase * 2.0)) * bob_amp - step_dip * 0.004
	var bob_x := sin(bob_phase) * bob_amp * 0.85
	# 蹲起平滑过渡（原来是一帧切换，镜头会“跳”一下）。
	eye_h = lerpf(eye_h, CROUCH_Y if crouching else EYE_Y, 1.0 - exp(-11.0 * delta))
	# 1.14：紧张值高了镜头会轻微发虚/晃动，像夜班熬到心慌。
	var sway := tension * tension
	# 1.18：奔跑时视野轻微拉伸。1.19：固定第一人称机位（不再有第三人称视角）。
	camera.fov = lerpf(camera.fov, VS.fov + 3.4 * sprint_blend, 1.0 - exp(-6.0 * delta))
	_sync_hand_fov(camera.fov)
	camera.position = Vector3(bob_x + sin(now * 1.7) * 0.012 * sway, eye_h + breathe + bob_y + sin(now * 2.3) * 0.006 * sway, 0)
	camera.rotation = Vector3(pitch + sin(now * 2.1) * 0.006 * sway, yaw, view_roll + sin(now * 1.3) * 0.011 * sway)

	# 手臂与腿摆动：手电随视角俯仰下压（带一点延迟），行走时与镜头反相轻摆。
	var sw := clampf(sin(bob_phase) * bob_amp * 2.9, -0.075, 0.075)
	arm_lag=arm_lag.lerp(Vector2.ZERO,1.0-exp(-delta*9.4))
	kick=move_toward(kick,0,delta*5.7)
	var dip:=sin(kick*PI)
	var reach:=sin(clampf(use_elapsed,0.0,1.0)*PI)
	if press_elapsed<1.0:
		press_elapsed=minf(1.0,press_elapsed+delta/0.34)
		var press:=smoothstep(0,0.38,press_elapsed)-smoothstep(0.54,1,press_elapsed)
		suede.set_shader_parameter("press",press)
		switch_cap.position.y=(0.043 if flash_on else 0.047)-press*0.002
	var resting:=-0.076 if not world.staged.is_empty() else 0.0
	var vp_pitch := clampf(pitch, -1.1, 0.75)
	# 机位：机身略向内收（0.33→0.26），低头时手电跟着视角下压 72%，转视角有惯性滞后。
	arm_r.rotation.x = -sw * 0.42 + arm_lag.y * 0.85 + vp_pitch * 0.72 - 0.050 * dip - 0.085 * reach - 0.035 * sprint_blend + 0.018 * land_bounce
	arm_r.rotation.y = lerp_angle(arm_r.rotation.y, fit_yaw + arm_lag.x * 0.9 + 0.03 * sin(bob_phase) * clampf(bob_amp * 40.0, 0.0, 1.0), 1.0 - exp(-14.0 * delta))
	arm_r.rotation.z = lerp_angle(arm_r.rotation.z, arm_lag.x * 0.8 - 0.059 * vel_smooth.x - 0.02 * sprint_blend, 1.0 - exp(-8.0 * delta))
	arm_r.position.x = fit_arm.x + bob_x * 0.62 * fit_scale - arm_lag.x * 0.21 + 0.012 * sprint_blend
	arm_r.position.y = lerpf(arm_r.position.y, fit_arm.y + 0.002 - 0.003 * lift_speed + bob_y * 0.42 * fit_scale + breathe * 0.42 - 0.009 * dip + resting + 0.024 * reach - 0.016 * sprint_blend - 0.014 * land_bounce + 0.004 * step_dip, 1.0 - exp(-13.0 * delta))
	arm_r.position.z = lerpf(arm_r.position.z, fit_arm.z + 0.005 - 0.020 * dip - 0.026 * reach - 0.018 * sprint_blend + 0.005 * sin(bob_phase * 2.0) * clampf(bob_amp * 36.0, 0.0, 1.0), 1.0 - exp(-12.0 * delta))

	# 身体：自定义人物模型跟着步频摆腿（CharacterActor），默认外观仍用程序化裤腿。
	legs.rotation.y = yaw
	if self_actor != null and is_instance_valid(self_actor):
		self_actor.set_flight(airborne, delta)
		self_actor.set_motion(moving and not airborne, move01)
		self_actor.set_pose(0.0, crouching, vel_smooth, delta)
	if proc_body != null and proc_body.visible:
		proc_body.scale.y = 0.72 if crouching else 1.0
		leg_l.position.z = sw
		leg_r.position.z = -sw
	legs.visible = true

	var look := -camera.global_transform.basis.z
	if flash_on:
		# 根据前方墙距减光，防止贴墙时反射一片白；1.12 整体提高一档亮度。
		var torch := world_flashlight()
		var distance := 2.8
		for i in range(1,33):
			var probe := torch.global_position + look * (i * 0.1)
			if world.is_blocked(probe.x,probe.z) or probe.y <= 0 or probe.y >= 3.5:
				distance = i * 0.1
				break
		var energy := clampf(1.9 + 0.42 * distance * distance, 2.6, 4.6)
		# 1.14 低电量（<25%）：光斑抽搐变暗，提醒关灯回充。
		if battery < 0.25:
			var tb := float(Time.get_ticks_msec()) * 0.001
			var fl := 0.55 + 0.45 * sin(tb * 43.0 + sin(tb * 7.1) * 2.0)
			if sin(tb * 1.9) > 0.86:
				fl *= 0.25
			fl = clampf(fl, 0.0, 1.0)
			energy *= 0.42 + 0.58 * fl
			if spill != null:
				spill.light_energy = 0.36 * (0.4 + 0.6 * fl)
		elif spill != null:
			spill.light_energy = 0.36
		torch.light_energy = energy
	var hint: String = "" if airborne else world.get_prompt(global_position, look,camera.position.y)
	if not airborne and assist_prompt.is_valid():
		var help: String = assist_prompt.call()
		if help != "": hint = help
	if world.signal_prompt != null:
		world.signal_prompt.call(hint)

# 1.14：电量、体力、紧张值的统一推进（每物理帧）。
func _tick_vitals(delta: float) -> void:
	# 手电电量：开着耗电（约 170~200 秒用完），关着靠手摇缓慢回充。
	if flash_on:
		battery = maxf(0.0, battery - delta / (170.0 if not phone else 200.0))
		if battery <= 0.0:
			set_flash(false)
	else:
		battery = minf(1.0, battery + delta / 420.0)
	# 紧张值：暗处上升，亮灯处恢复，只开手电恢复得慢；靠近远处人影加快。
	var lit := false
	if world != null and world.has_method("is_lit"):
		lit = world.is_lit(global_position)
	if lit:
		tension = maxf(0.0, tension - delta * 0.12)
	elif flash_on:
		tension = maxf(0.0, tension - delta * 0.045)
	else:
		tension = minf(1.0, tension + delta * 0.06)
	if world != null:
		var h = world.get("horror")
		if h != null:
			for wrec in h.watchers:
				var wn = wrec["node"]
				if wn != null and is_instance_valid(wn):
					var dd: float = wn.global_position.distance_to(global_position)
					if dd < 9.0:
						tension = minf(1.0, tension + delta * 0.22 * (1.0 - dd / 9.0))
	if audio != null:
		audio.set_heartbeat(tension)

func set_flash(on: bool) -> void:
	# 电量耗尽后要回到 12% 以上才能再开手电。
	if on and battery <= 0.12:
		on = false
	if flash_on!=on and audio and input_enabled:
		kick=1.0
		press_elapsed=0.0
		audio.switch_click()
	flash_on = on
	var sl := world_flashlight()
	if sl:
		sl.visible = on
	if spill != null:
		spill.visible = on
		spill.light_energy = 0.36 if on else 0.0
	if switch_cap:
		switch_cap.position.y = 0.043 if on else 0.047
		indicator.emission_energy_multiplier = 0.93 if on else 0.0
	flash_changed.emit(on)
