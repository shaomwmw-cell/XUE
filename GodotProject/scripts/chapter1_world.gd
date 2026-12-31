extends Node3D
class_name Chapter1World

const B = preload("res://scripts/builder.gd")
const G = preload("res://scripts/texture_gen.gd")
const P = preload("res://scripts/pbr.gd")
const Models = preload("res://scripts/models.gd")
const AudioGen = preload("res://scripts/audio_gen.gd")

const Art = preload("res://scripts/ward_art.gd")
const CELL := 3.2
const COLS := 22
const ROWS := 16
const GRID := [
	"######################",
	"#.......#....#.......#",
	"#.......#....#.......#",
	"#.......#....#.......#",
	"#####.#.##..##.##.####",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"#.....#........#.....#",
	"###.#####..######..###",
	"#......#......#......#",
	"#.............#......#",
	"#......#......#......#",
	"##########.###########",
	"#....................#",
	"######################"
]

var access:=preload("res://scripts/night_access.gd").new()
var phone:=preload("res://scripts/touch_deck.gd").wanted()
var shift:=preload("res://scripts/after_hours.gd").new()
var equipment := preload("res://scripts/ward_equipment.gd").new()
var calls := preload("res://scripts/night_calls.gd").new()
var horror=preload("res://scripts/horror_fx.gd").new()
var anomalies=preload("res://scripts/anomaly_fx.gd").new()
var staged:Dictionary={}
var aim_point:=Vector3.ZERO
var occluders:Array[AABB]=[]
var scare_request:Dictionary={}
var rounds:=preload("res://scripts/night_rounds.gd").new()
var puzzles:=preload("res://scripts/room_puzzles.gd").new()
var audio: AudioGen
var cell_solids:Dictionary={}
var solid_boxes: Array[AABB] = []
var interactables: Array = []
var doors: Dictionary = {}
var flicker_lamps: Array = []
var room_lamps: Array = []
var switches: Array = []
var lanterns: Array = []
var dolls: Array = []
var scare_entity: Node3D
var scare_timer: float = 0.0
var stretcher_node: Node3D
var flags: Dictionary = {}
var collected: Array = []
var journal: Array = []
var archives: int = 0
var current_prompt: String = ""
var signal_doc = null
var signal_clear = null
var signal_prompt = null
var signal_scare = null
var signal_narrate = null
var signal_observe = null
var lights_on: bool = true
var switch_nodes: Array = []
var building_name := "门诊楼"
var spawn_pos:=Vector3.ZERO
var spawn_yaw:=0.0

# 1.12：交互门槛（先读到上一线索，下一交互才出现/可点）与纯旁白观察项。
const UNLOCK := {
	"rx_key": ["f:register"],
	"rx_order": ["d:rx"],
	"med_12": ["f:rx_order"], "med_03": ["f:rx_order"], "med_19": ["f:rx_order"], "med_07": ["f:rx_order"],
	"duty_key": ["f:rx_order"],
	"account_key": ["f:handover"], "bed_key": ["f:handover"], "sealed": ["c:account_key", "c:bed_key"],
}
const OBSERVE_TEXT := {
	"visits": "探视登记的最后一栏写着：「请从急诊通道东端接人。」保安把离院时间全划掉了。",
	"missing": "退回的病历上写着：第 307 号病历查无此人。送件人和收件人的工号，一模一样。",
	"number": "叫号条：02:58 306 号，02:59 308 号，03:00 307 号。下一行重复印着：请陪同人员先行离开。",
	"vial": "库房退回一瓶没拆封的生理盐水，瓶签印着明天的日期。退药人：周明远。",
	"prescription": "配药单上写的不是药：朱砂三钱、铜钱七枚、长明灯油一盅。背面铅笔字：药房后门的锁，保安有钥匙。",
	"lift_log": "电梯检修簿：三楼以上只有水箱间。可凌晨两点五十九分，井道里响了一声到站铃。",
	"transfer": "护工只推来一辆空车，刹车没有松过。签字的时候，秤上却多出了一个人的重量。",
}
# 1.14 查房异常：随线索进度悄悄出现的“不对劲”，走近对准可上报。
const ANOM_DEFS := [
	{"id": "a1_shoes", "kind": "shoes", "pos": Vector3(-22.8, 0.0, 1.6), "yaw": 0.5, "focus_y": 0.15,
	 "name": "候诊区的黑布鞋", "note": "候诊区椅子前，多了一双鞋头朝里的黑布鞋。鞋底还是湿的。你把它记进了交班本。"},
	{"id": "a2_candles", "kind": "candles", "pos": Vector3(4.8, 0.0, 1.4), "yaw": 0.2, "focus_y": 0.2,
	 "name": "大厅的蜡烛", "note": "大厅角落多了三支白蜡烛和一碗香灰。你确定进门时那里什么都没有。"},
	{"id": "a3_bowl", "kind": "bowl", "pos": Vector3(1.6, 0.0, 11.2), "yaw": 0.0, "focus_y": 0.15,
	 "name": "电梯厅的香碗", "note": "电梯厅地上摆着一只白瓷碗，三炷香还燃着。碗底压着一张黄纸。"},
	{"id": "a4_cloth", "kind": "cloth", "pos": Vector3(-8.0, 0.0, 11.2), "yaw": 0.0, "focus_y": 1.75,
	 "name": "走廊的白布", "note": "走廊顶上垂下三条白布，像谁把孝布晾在了这里。"},
	{"id": "a5_lantern", "kind": "lantern", "pos": Vector3(14.4, 0.0, 20.8), "yaw": 0.0, "focus_y": 2.25,
	 "name": "多出的白灯笼", "note": "急诊通道多了一盏白灯笼，火苗一动不动。你路过时，它才轻轻晃了一下。"},
]
var _fx_done:Dictionary={}
var _event_timers:Array=[]
var _intro_pending:=true
var _intro_timer:=0.0
var _guide:OmniLight3D
var _indicator_mats:Array=[]
var _indicator_lights:Array=[]
var _lamp_fx:Dictionary={}

func setup(a: AudioGen, callbacks: Dictionary, progress := Callable()) -> void:
	audio = a
	if callbacks.has("doc"): signal_doc = callbacks["doc"]
	if callbacks.has("clear"): signal_clear = callbacks["clear"]
	if callbacks.has("prompt"): signal_prompt = callbacks["prompt"]
	if callbacks.has("scare"): signal_scare = callbacks["scare"]
	if callbacks.has("narrate"): signal_narrate = callbacks["narrate"]
	if callbacks.has("observe"): signal_observe = callbacks["observe"]
	await _build(progress)

func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / CELL + float(COLS) / 2.0)), int(floor(z / CELL + float(ROWS) / 2.0)))

# 医疗转运箱有各自的顶部支撑面；其余家具和门仍走原来的不可跨越碰撞。
var step_boxes:Array[AABB]=[]

func step_height(x:float,z:float)->float:
	for box in step_boxes:
		if x>=box.position.x and x<=box.end.x and z>=box.position.z and z<=box.end.z:return box.end.y
	return 0.0

func is_blocked(x:float,z:float,feet_y:=0.0)->bool:
	if x > 39.0: return equipment.vault_blocked(x,z)
	if feet_y+0.0005<step_height(x,z):return true
	if stretcher_node != null and absf(x-stretcher_node.position.x)<1.025 and absf(z-stretcher_node.position.z)<0.42:
		return true
	var c := cell_of(x, z)
	if c.y < 0 or c.y >= ROWS or c.x < 0 or c.x >= COLS:
		return true
	if GRID[c.y][c.x] == "#":
		return true
	for d in doors.values():
		if not d["open"] and d["cell"] == c:
			if absf((x-d["pos"].x) if d["axis"]=="v" else (z-d["pos"].z))<0.11:
				return true
	# 实体家具阻挡：玩家不再能走进桌/椅/柜/床/轮椅等模型内部（此前只挡墙格与门）
	for b:AABB in cell_solids.get(c,[]):
		if x >= b.position.x and x <= b.position.x + b.size.x \
			and z >= b.position.z and z <= b.position.z + b.size.z:
			return true
	return false

const FURNITURE_MIN_H := 0.34
const FURNITURE_MIN_XZ := 0.18

func _collect_solid_furniture() -> void:
	solid_boxes.clear()
	occluders.clear()
	_scan_furniture(self, "")
	# 药柜采用薄背板和层板，几何扫描会忽略它们；明确登记整体占位。
	var shelf_pos := Vector3(_wx(1.35), 0, _wz(11.0))
	solid_boxes.append(AABB(shelf_pos + Vector3(-0.25, 0, -2.2), Vector3(0.50, 2.25, 4.4)))

	cell_solids.clear()
	for b in solid_boxes:
		var lo:=cell_of(b.position.x,b.position.z)
		var hi:=cell_of(b.end.x,b.end.z)
		for x in range(lo.x,hi.x+1):
			for z in range(lo.y,hi.y+1):
				var cell:=Vector2i(x,z)
				if not cell_solids.has(cell):cell_solids[cell]=[]
				cell_solids[cell].append(b)

func _scan_furniture(n: Node, path: String) -> void:
	# 隐藏节点（如惊吓体）不参与碰撞；只看节点自身 visible：构建期世界根节点可能整体隐藏（手机加载页），
	# 根节点自身不参与可见性判断，否则整栋楼家具的碰撞都会被跳过。
	if n is MeshInstance3D and n.name.begins_with("struct_jamb"):
		solid_boxes.append(n.global_transform*n.mesh.get_aabb())
		return
	if n == stretcher_node:
		return
	if n.has_meta("footprint"):
		var box:AABB=n.global_transform * n.get_meta("footprint")
		solid_boxes.append(box)
		if box.end.y>1.18:occluders.append(box)
		return
	if path != "" and n is Node3D and not n.visible:
		return
	var p: String = path + "/" + n.name if path != "" else n.name
	if n is MeshInstance3D and n.mesh != null and not p.contains("/struct_"):
		var a: AABB = n.global_transform * n.mesh.get_aabb()
		# 只登记有体积、落地/低位的家具；排除大平面、贴地薄片、细杆、壁挂与吊顶件
		if a.size.x < 20.0 and a.size.z < 20.0 and a.size.y > FURNITURE_MIN_H \
			and minf(a.size.x, a.size.z) > FURNITURE_MIN_XZ and a.position.y < 1.9:
			if a.end.y>1.18:occluders.append(a)
			solid_boxes.append(AABB(Vector3(a.position.x, 0.0, a.position.z),
				Vector3(a.size.x, 1.0, a.size.z)))
	for c in n.get_children():
		_scan_furniture(c, p)

func _wx(c: float) -> float:
	return (c - float(COLS) / 2.0 + 0.5) * CELL

func _wz(r: float) -> float:
	return (r - float(ROWS) / 2.0 + 0.5) * CELL

func _floor_zone(room: Node3D, c0: float, c1: float, r0: float, r1: float, mat: Material) -> void:
	var w := (c1 - c0 + 1.0) * CELL
	var d := (r1 - r0 + 1.0) * CELL
	var cx := (_wx(c0) + _wx(c1)) * 0.5
	var cz := (_wz(r0) + _wz(r1)) * 0.5
	B.box(room, Vector3(w, 0.008, d), Vector3(cx, -0.002, cz), P.aged(mat)).name = "struct_floor_zone"

# 墙体表面锚点（GRID 墙格边界，单位 m），挂件/贴墙家具统一以此定位
const W_R0_S := -22.40   # row0 南面（挂号/收费处后墙）
const W_R4_S := -9.60    # row4 南面（候诊区北墙）
const W_R9_S := 6.40     # row9 南面（电梯厅/大厅北墙）
const W_R9_N_FACE := 3.20 # row9 墙格朝门诊大厅一侧的表面（挂墙件只能贴在实墙格上）
const W_R13_N := 16.00   # row13 北面（药房/值班室南墙）
const W_R15_N := 22.40   # row15 北面（急诊通道南墙）
const W_C6_E := -12.80   # col6 东面（候诊区/大厅西墙）
const W_C15_W := 12.80   # col15 西面（大厅东墙）

# 家具支撑面锚点：桌面/柜台面高度
const H_COUNTER := 1.065 # 柜台台面（B.box y=1.04 厚 0.05）
const H_DESK := 0.815    # B.desk 桌面（y=0.78 厚 0.07）

# 真实窗洞墙格（"c,r" -> 窗洞朝向轴："h" 沿 x，"v" 沿 z）
const WINDOW_CELLS := {
	"2,0": "h", "16,0": "h",
	"3,0":"booth","4,0":"booth","17,0":"booth","18,0":"booth",
	"4,15": "h", "8,15": "h", "12,15": "h", "16,15": "h",
	"0,2": "v", "0,6": "v", "0,11": "v",
	"21,2": "v", "21,6": "v", "21,11": "v",
	"6,6": "v", "6,7": "v", "15,6": "v", "15,7": "v",
}
# 房间/区域连接口：加 2.25m 门洞过梁，消除 3.5m 全高"格子缺口"
const DOORWAY_CELLS := [
	[5, 4], [7, 4], [10, 4], [11, 4], [14, 4], [17, 4],
	[3, 9], [9, 9], [10, 9], [17, 9], [18, 9],
]

func _build(progress := Callable()) -> void:
	# 分段构建仅在手机进场时启用。所有节点和渲染资源仍在主线程创建。
	if progress.is_valid():await progress.call(10,"准备地面与吊顶")
	spawn_pos = Vector3(_wx(11.5), 0, _wz(8.0))
	spawn_yaw = 0.0
	# 80/90 年代老医院的真实扫描材质（8K，按米平铺）
	var floor_mat := P.surface_m("tile_floor", Vector2(COLS * CELL, ROWS * CELL), Color(0.58, 0.64, 0.62))
	var ceil_mat := P.surface_m("ceiling", Vector2(COLS * CELL, ROWS * CELL), Color(0.59, 0.64, 0.61))
	var trim_mat := B.m("trim", Color(0.10, 0.12, 0.11), 0.82)
	var tile_mat := ShaderMaterial.new()
	tile_mat.shader=preload("res://scripts/vitreous.gdshader")
	var rail_mat := P.get_mat("metal", Vector2(1, 1), Color(0.86, 0.90, 0.88))
	var metal := P.get_mat("metal", Vector2(1, 1), Color(0.78, 0.82, 0.80))
	var dark_wood := P.get_mat("wood", Vector2(1, 1), Color(0.72, 0.62, 0.52))

	var room := Node3D.new()
	add_child(room)
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.016, 0.017, 0.020)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("6d858f")
	# 1.12：环境压暗，让手电光斑与指示灯成为主要光源；暗部仍留一点轮廓。
	env.ambient_light_energy=0.24
	var night_sky:=Sky.new()
	var sky_material:=PanoramaSkyMaterial.new()
	sky_material.panorama=load("res://assets/hdri/hospital_room_4k.hdr")
	sky_material.energy_multiplier=0.106
	night_sky.sky_material=sky_material
	env.sky=night_sky
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.volumetric_fog_enabled=not phone
	env.volumetric_fog_density=0.038
	env.volumetric_fog_length=22.0
	env.volumetric_fog_albedo=Color("839d9c")
	env.volumetric_fog_ambient_inject=0.16
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.ssao_enabled = not phone
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.15
	# 水磨石有潮气但不是镜面：开 SSR 让灯与水渍产生倒影，
	# 用较浅的淡入与更严的深度容差抑制家具底部的条纹拖影。
	env.ssr_enabled = not phone
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.38
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.12
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_strength = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.055, 0.070, 0.066)
	env.fog_light_energy = 0.8
	env.fog_density = 0.025 if phone else 0.009
	env.fog_sky_affect = 0.0
	amb.environment = env
	add_child(amb)
	if not phone:_air_dust(room)

	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(COLS * CELL, ROWS * CELL)
	fl.mesh = pm; fl.material_override = P.aged(floor_mat)
	room.add_child(fl)
	var cl := MeshInstance3D.new()
	var cm := PlaneMesh.new(); cm.size = Vector2(COLS * CELL, ROWS * CELL)
	cl.mesh = cm; cl.material_override = ceil_mat
	cl.position.y = 3.5; cl.rotation.x = PI
	room.add_child(cl)

	if progress.is_valid():await progress.call(15,"铺设走廊")
	# 分区地面：走廊/药房/处置室铺不同材质，按米平铺 UV
	_floor_zone(room, 7.0, 15.0, 5.0, 9.0, P.surface_m("terrazzo", Vector2(28.8, 16.0), Color(0.52, 0.58, 0.56)))
	_floor_zone(room, 8.0, 14.0, 10.0, 13.0, P.surface_m("terrazzo", Vector2(22.4, 12.8), Color(0.46, 0.52, 0.50)))
	_floor_zone(room, 1.0, 7.0, 10.0, 13.0, P.surface_m("terrazzo_dark", Vector2(22.4, 12.8), Color(0.56, 0.60, 0.58)))
	_floor_zone(room, 1.0, 21.0, 14.0, 15.0, P.surface_m("terrazzo_dark", Vector2(67.2, 6.4), Color(0.50, 0.54, 0.52)))
	_floor_zone(room, 16.0, 21.0, 5.0, 9.0, P.surface_m("tile_floor", Vector2(19.2, 16.0), Color(0.58, 0.64, 0.62)))

	if progress.is_valid():await progress.call(19,"布置墙体")
	# 墙体：连续墙段合并 + 真实窗洞格替换 + 医院瓷砖墙裙/防撞扶手
	for r in ROWS:
		var c := 0
		while c < COLS:
			if GRID[r][c] != "#" or WINDOW_CELLS.has("%d,%d" % [c, r]):
				c += 1
				continue
			var start := c
			while c < COLS and GRID[r][c] == "#" and not WINDOW_CELLS.has("%d,%d" % [c, r]):
				c += 1
			var n := c - start
			var cx := (_wx(float(start)) + _wx(float(c - 1))) * 0.5
			var cz := _wz(float(r))
			B.box(room, Vector3(n * CELL, 3.5, CELL), Vector3(cx, 1.75, cz),
				P.aged(P.surface("paint",Vector2.ONE,Color(0.92,0.96,0.92)),true))
			var trim_w := n * CELL
			for side in [-1, 1]:
				var nr: int = r + side
				var has_open := false
				for k in range(start, start + n):
					if nr >= 0 and nr < ROWS and GRID[nr][k] != "#":
						has_open = true
						break
				if not has_open:
					continue
				var pz := cz + float(side) * CELL * 0.5
				B.hospital_wall_finish(room, Vector3(cx, 0, pz), trim_w, "h", tile_mat, rail_mat, trim_mat, side < 0)
				B.box(room, Vector3(trim_w, 0.05, 0.05), Vector3(cx, 3.46, pz), trim_mat).name = "struct_cornice"
	if progress.is_valid():await progress.call(23,"安装门窗")
	# 单独构建窗洞墙格
	for row in ROWS:
		for col in range(1,COLS-1):
			if GRID[row][col] != ".": continue
			for dir in [-1,1]:
				if GRID[row][col+dir]=="#" and not WINDOW_CELLS.has("%d,%d"%[col+dir,row]):
					B.hospital_wall_finish(room,Vector3(_wx(col)+dir*CELL/2,0,_wz(row)),CELL,"v",tile_mat,rail_mat,trim_mat,dir>0)
	for key: String in WINDOW_CELLS.keys():
		if WINDOW_CELLS[key]=="booth":continue
		var parts := key.split(",")
		var wc := int(parts[0]); var wr := int(parts[1])
		B.window_unit(room, Vector3(_wx(float(wc)), 0.0, _wz(float(wr))), str(WINDOW_CELLS[key]))
	# 房间与走廊的门洞过梁
	for dw: Array in DOORWAY_CELLS:
		B.doorway_header(room, Vector3(_wx(float(dw[0])), 0.0, _wz(float(dw[1]))), CELL, "h")
	if progress.is_valid():await progress.call(27,"准备挂号处")
	_build_registration(room, dark_wood, metal)
	_build_cashier(room, dark_wood, metal)
	if progress.is_valid():await progress.call(31,"布置候诊区")
	_build_waiting(room, dark_wood, metal)
	if progress.is_valid():await progress.call(34,"布置门诊大厅")
	_build_lobby(room, dark_wood, metal)
	if progress.is_valid():await progress.call(37,"整理药房")
	_build_pharmacy(room, dark_wood, metal)
	_build_elevator(room, metal)
	if progress.is_valid():await progress.call(41,"准备值班室")
	_build_guard_room(room, dark_wood, metal)
	_build_treatment(room, metal)
	_build_emergency(room, metal)
	if progress.is_valid():await progress.call(45,"放置病床")
	_build_hospital_details(room, metal)
	if progress.is_valid():await progress.call(49,"检查器械")
	_build_hospital_props(room, metal)
	if progress.is_valid():await progress.call(53,"整理病区")
	_build_hospital_dressing(room, metal)
	_build_lobby_dressing(room, metal)
	if progress.is_valid():await progress.call(57,"悬挂病区标牌")
	Art.dress(room)
	Art.entry(room)
	if progress.is_valid():await progress.call(61,"安装设备")
	for side in [-1,1]:
		_potted_plant(room,Vector3(1.93*side,0,-21.93))
		_potted_plant(room,Vector3(5.74*side,0,-14.03))
	Art.headwall(room,18.1,"01")
	Art.headwall(room,27.6,"02")
	for x in [16.55,16.86,29.35,29.66]:
		Art.oxygen(room,Vector3(x,0,-9.24))
	for x in [-14.91,-14.56,10.84,11.17]:
		Art.oxygen(room,Vector3(x,0,19.51))
	if progress.is_valid():await progress.call(65,"接通应急照明")
	_build_lights_and_switches(room)
	_build_night_guides(room)
	_build_indicators(room)
	if progress.is_valid():await progress.call(69,"登记门禁")
	_build_doors(room)
	_build_items(room)
	calls.build(room, interactables, 0)
	if progress.is_valid():await progress.call(74,"整理病历")
	rounds.build(room,interactables)
	_build_room_puzzles(room)
	if progress.is_valid():await progress.call(78,"核对夜班记录")
	shift.build(room,rounds)
	access.build(room,rounds,doors)
	access.on_opened=Callable(self,"_after_progress")
	_apply_story_setup()
	horror.setup(room, audio)
	anomalies.setup(self, room, audio, ANOM_DEFS)
	for q in [Vector3(5.07,0.004,-1.35),Vector3(-10.35,0.004,-6.45)]:
		var case_size:=Vector3(0.704,0.275,0.43)
		Models.instance("medbox",room,q,0,case_size.y,case_size.x,case_size.z)
		step_boxes.append(AABB(q-Vector3(case_size.x,0,case_size.z)*0.5,case_size))
	rounds.call_next(false)
	if progress.is_valid():await progress.call(82,"检查走廊")
	_build_scare_entity(room)
	_build_wear(room)
	_build_stains(room)
	if progress.is_valid():await progress.call(86,"检查通行区域")
	# 场景构建完毕后登记实体家具的水平占位，供玩家碰撞使用
	_collect_solid_furniture()
	if progress.is_valid():await progress.call(89,"调整可视距离")
	if phone:await _phone_lod(room, progress)
	_refresh_gates()

func _dynamic_roots(room:Node3D)->Array:
	var ex:Array=[]
	var st:=room.find_child("struct_stains",true,false)
	if st!=null:ex.append(st)
	for d in doors.values():
		if d.get("leaf",null)!=null:ex.append(d.leaf)
		for lf in d.get("leaves",[]):
			if lf!=null:ex.append(lf)
	for it in interactables:
		if it.get("node",null)!=null:ex.append(it.node)
	for doll in dolls:ex.append(doll)
	for ln in lanterns:ex.append(ln)
	for lamp in room_lamps:ex.append(lamp)
	for sw in switches:
		if sw.get("node",null)!=null:ex.append(sw.node)
	if scare_entity!=null:ex.append(scare_entity)
	if stretcher_node!=null:ex.append(stretcher_node)
	if rounds.drawer!=null:ex.append(rounds.drawer)
	for id in rounds.med_drawers:
		if rounds.med_drawers[id]!=null:ex.append(rounds.med_drawers[id])
	if shift.nurse!=null:ex.append(shift.nurse)
	for leaf in shift.lift_leaves:ex.append(leaf)
	if shift.lift_key!=null:ex.append(shift.lift_key)
	if shift.receiver!=null:ex.append(shift.receiver)
	if shift.tether!=null:ex.append(shift.tether)
	if horror.root!=null:ex.append(horror.root)
	if anomalies.root!=null:ex.append(anomalies.root)
	return ex

func _phone_lod(room:Node3D, progress:=Callable())->void:
	# 先做静态合批（只合静态装饰），再做逐物体的可见距离裁剪。
	if progress.is_valid():await progress.call(90,"优化手机画面")
	B.merge_static(room,_dynamic_roots(room))
	if progress.is_valid():await progress.call(91,"调整可视距离")
	# 手机端只保留手电投影；房间灯不投影，并用较远的距离淡出代替硬裁剪。
	# 原 10.5m 淡出会让走廊尽头全黑，改为 17m 起、6m 过渡。
	for l in room.find_children("*","Light3D",true,false):
		l.shadow_enabled=false
		l.distance_fade_enabled=true
		l.distance_fade_begin=17.0
		l.distance_fade_length=6.0
	for m in room.find_children("*","MeshInstance3D",true,false):
		if m.mesh==null:continue
		var extent:Vector3=(m.global_transform*m.mesh.get_aabb()).size
		var span:=extent[extent.max_axis_index()]
		m.lod_bias=0.36
		# 原 7/13/21m 硬裁剪会让走廊远端的药品、门牌直接消失；改为 15/27/45m 并做 2m 渐隐。
		var cut:=0.0
		if span<0.18:
			cut=15.0
		elif span<0.8:
			cut=27.0
		elif span<2.16:
			cut=45.0
		if cut>0.0:
			m.visibility_range_end=cut
			m.visibility_range_end_margin=2.0
			m.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if span<0.18:
			m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for label in room.find_children("*","Label3D",true,false):
		label.visibility_range_end=20.0
		label.visibility_range_end_margin=2.0
		label.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# 破损几何与满墙告示：只布置在整圈实墙（row0/row15、col0/col21）与
# 已确认的实墙段上，节点名含 struct_，不触碰碰撞盒与门洞。
func _build_wear(room:Node3D)->void:
	var z_s:=_wz(0.0)+CELL*0.5+0.012
	var z_n:=_wz(float(ROWS-1))-CELL*0.5-0.012
	var x_w:=_wx(0.0)+CELL*0.5+0.012
	var x_e:=_wx(float(COLS-1))-CELL*0.5-0.012
	# 只对完整墙格做旧，不能把告示贴到玻璃和工作间开口上。
	for r in [0,ROWS-1]:
		for c in range(1,COLS-1):
			if WINDOW_CELLS.has("%d,%d"%[c,r]) or GRID[1 if r==0 else ROWS-2][c]!=".":continue
			if r==0 and c in [9,10,11,12]:continue
			if (c+r)%3==0:continue
			var p:=Vector3(_wx(c),0,z_s if r==0 else z_n)
			B.wall_peel(room,p,2.45,"h",57+c+r)
	for r in [1,3,5,8,10,12]:
		B.wall_peel(room,Vector3(x_w,0,_wz(r)),2.45,"v",71+r)
		B.notice_wall(room,Vector3(x_e,0,_wz(r)),2.45,"v",91+r)
	# 玩家常看的内墙实墙段：满墙告示与墙皮剥落交替，避开已有公告栏/挂钟/标牌。
	B.notice_wall(room,Vector3(-28.0,0,W_R4_S+0.012),9.0,"h",141)
	B.wall_peel(room,Vector3(-6.4,0,W_R4_S+0.012),5.6,"h",151)
	B.notice_wall(room,Vector3(15.9,0,W_R4_S+0.012),5.6,"h",161)
	B.wall_peel(room,Vector3(-30.0,0,W_R9_S+0.012),8.0,"h",171)
	B.notice_wall(room,Vector3(21.0,0,W_R9_S+0.012),6.0,"h",181)
	# 吊顶缺板：避开灯盘坐标，取走廊与大厅上方几处
	for p in [Vector3(-14.0,3.49,-12.0),Vector3(9.4,3.49,-12.0),
			  Vector3(-6.0,3.49,1.0),Vector3(18.0,3.49,7.0),Vector3(-24.0,3.49,16.0)]:
		B.ceiling_gap(room,p,int(absf(p.x)+absf(p.z)))

# ---- 贴花去重复：地面积水 / 吊顶潮渍 / 外墙雨痕（薄面片，PC 与手机通用） ----
func _stain_tex() -> GradientTexture2D:
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	gr.colors = PackedColorArray([Color(0.050, 0.056, 0.042, 0.60), Color(0.060, 0.070, 0.050, 0.34), Color(0.060, 0.068, 0.050, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = gr
	t.width = 128
	t.height = 128
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

func _drip_tex() -> GradientTexture2D:
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	gr.colors = PackedColorArray([Color(0.045, 0.050, 0.040, 0.55), Color(0.050, 0.056, 0.045, 0.30), Color(0.050, 0.056, 0.045, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = gr
	t.width = 16
	t.height = 128
	t.fill = GradientTexture2D.FILL_LINEAR
	t.fill_from = Vector2(0.5, 0.0)
	t.fill_to = Vector2(0.5, 1.0)
	return t

func _stain_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return m

func _stain_quad(parent: Node3D, pos: Vector3, rot: Vector3, size: Vector2, mat: Material) -> void:
	if phone and parent.get_child_count() >= 30:return
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _build_stains(room: Node3D) -> void:
	# 全部挂在 struct_ 组下，避开家具/挂件碰撞扫描；不使用 3D Decal（手机渲染器不支持）。
	var g := Node3D.new()
	g.name = "struct_stains"
	room.add_child(g)
	var damp_mat := _stain_mat(_stain_tex())
	var drip_mat := _stain_mat(_drip_tex())
	# 地面水渍：走廊、大厅与房间入口，开手电时能看出地面不再是一整块平贴图
	for p in [Vector3(-1.6, 0.006, 18.2), Vector3(1.2, 0.006, 20.4), Vector3(-6.5, 0.006, 15.0),
			Vector3(8.9, 0.006, -3.2), Vector3(-2.4, 0.006, -5.0), Vector3(-24.8, 0.006, -1.4),
			Vector3(19.4, 0.006, 12.6), Vector3(-27.6, 0.006, 12.0), Vector3(22.4, 0.006, -18.4),
			Vector3(-20.5, 0.006, -16.4)]:
		_stain_quad(g, p, Vector3(-PI / 2, 0.3, 0.0), Vector2(1.05, 0.75), damp_mat)
	# 吊顶潮渍：避开灯盘网格交点
	for p in [Vector3(-3.2, 3.44, 17.4), Vector3(-9.4, 3.44, 19.2), Vector3(6.4, 3.44, 14.8),
			Vector3(-21.6, 3.44, -13.2), Vector3(4.8, 3.44, -12.4), Vector3(16.8, 3.44, 2.8),
			Vector3(-10.4, 3.44, 6.8), Vector3(25.2, 3.44, 17.6), Vector3(-28.4, 3.44, 6.6),
			Vector3(-12.6, 3.44, -3.4)]:
		_stain_quad(g, p, Vector3(PI / 2, 0.0, 0.4), Vector2(1.35, 1.05), damp_mat)
	# 外墙潮渍与雨痕：西/东外墙实墙段 + 南/北外墙实墙段（避开窗洞cols）
	for spec in [[Vector3(-31.98, 2.62, -20.4), PI / 2, 0.72], [Vector3(-31.98, 2.62, -0.6), PI / 2, 0.86],
			[Vector3(-31.98, 2.62, 14.8), PI / 2, 0.78], [Vector3(31.98, 2.62, -8.4), -PI / 2, 0.82],
			[Vector3(31.98, 2.62, 0.6), -PI / 2, 0.74], [Vector3(31.98, 2.62, 14.8), -PI / 2, 0.80],
			[Vector3(-30.4, 2.62, -22.38), 0.0, 0.70], [Vector3(-15.2, 2.62, -22.38), 0.0, 0.90],
			[Vector3(12.8, 2.62, -22.38), 0.0, 0.76], [Vector3(29.6, 2.62, -22.38), 0.0, 0.82],
			[Vector3(-27.2, 2.62, 22.38), PI, 0.84], [Vector3(-14.4, 2.62, 22.38), PI, 0.72],
			[Vector3(10.4, 2.62, 22.38), PI, 0.90], [Vector3(26.4, 2.62, 22.38), PI, 0.74]]:
		var p:Vector3=spec[0]
		var ry:float=spec[1]
		_stain_quad(g,p,Vector3(0.0,ry,0.35),Vector2(float(spec[2]),0.36),damp_mat)
		for k in 3:
			var dx:=(float(k)-1.0)*float(spec[2])*0.36
			var off:=Vector3(dx,0,0).rotated(Vector3.UP,ry)
			_stain_quad(g,p+off+Vector3(0,-0.16,0)+Vector3(0,0,0).rotated(Vector3.UP,ry),Vector3(0.0,ry,0.0),Vector2(0.055,0.52+0.2*k),drip_mat)

func _make_sign(room: Node3D, pos: Vector3, rot_y: float, title: String, sub: String, accent: Color) -> void:
	# 统一医院科室牌：白底青绿框 + 深色中文，全部按墙面/门洞锚点贴装，绝不悬空
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	room.add_child(g)
	# 90 年代医院青绿底白字科室牌（圆角实体，避免 PlaneMesh 背面剔除与 z-fighting）
	var border := MeshInstance3D.new()
	border.mesh = B.rounded_mesh(Vector3(1.62, 0.52, 0.026))
	border.material_override = B.m("plaque_border", Color(0.76, 0.79, 0.74), 0.55, 0.04, null, Color(0.42, 0.46, 0.42), 0.14)
	g.add_child(border)
	var face := MeshInstance3D.new()
	face.mesh = B.rounded_mesh(Vector3(1.54, 0.44, 0.030))
	face.material_override = B.m("plaque_face", Color(0.13, 0.32, 0.28), 0.62, 0.04, null, Color(0.10, 0.24, 0.20), 0.32)
	g.add_child(face)
	var bar := MeshInstance3D.new()
	bar.mesh = B.rounded_mesh(Vector3(0.09, 0.44, 0.032))
	bar.material_override = B.m("plaque_bar_" + str(accent.to_html()), accent, 0.6)
	bar.position = Vector3(-0.72, 0, 0)
	g.add_child(bar)
	B.label3d(g, title, Vector3(0, 0.07, 0.024), 0.0, 0.145, Color(0.96, 0.95, 0.88))
	if sub != "":
		B.label3d(g, sub, Vector3(0, -0.13, 0.024), 0.0, 0.075, Color(0.92, 0.84, 0.62))

func _build_registration(room: Node3D, wood: Material, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(3.5), 2.68, W_R0_S + 0.03), 0.0, "挂号处", "01", Color(0.14, 0.42, 0.36))
	# 长柜台贴 row0 后墙：柜台背面 = W_R0_S，台面 = H_COUNTER
	var cx := _wx(3.5)
	var cz := W_R0_S + 0.31
	var top_z := cz + 0.16
	# 挂号柜台：3 张真实 CC0 金属办公桌拼成 6m 连续柜台，桌面顶锚定 H_COUNTER
	for i in 3:
		Models.instance("office_desk", room, Vector3(cx - 2.0 + float(i) * 2.0, 0.0, cz),
			0.0, H_COUNTER, 2.0, 0.62)
	Models.instance("medbox", room, Vector3(cx - 2.2, H_COUNTER, top_z), 0.0, 0.24, 0.36, 0.24)
	for k in 3:
		B.box(room, Vector3(0.34, 0.02, 0.03), Vector3(cx - 1.0, H_COUNTER + 0.01, top_z - 0.08 + float(k) * 0.07), metal)
	Models.instance("bottle", room, Vector3(cx + 2.0, H_COUNTER, top_z), 0.0, 0.16, 0.10, 0.10)
	B.cyl(room, 0.05, 0.14, Vector3(cx + 2.5, H_COUNTER + 0.07, top_z), metal, 10)
	for k in 3:
		B.cyl(room, 0.006, 0.22, Vector3(cx + 2.46 + float(k) * 0.03, H_COUNTER + 0.18, top_z),
			B.m("pen", Color(0.12, 0.12, 0.14)), 6)
	# 排队隔离柱
	for i in 2:
		_queue_post(room,Vector3(-24.4+i*4.0,0,-19.84),metal)
	B.wall_board(room,Vector3(-30.14,1.82,W_R0_S+0.04),1.35,0.89,0,"挂号须知")
	B.vent(room, Vector3(-25.16, 2.95, W_R0_S + 0.03))
	B.fire_extinguisher(room, Vector3(_wx(1.1), 0, _wz(3.3)))

func _build_cashier(room: Node3D, wood: Material, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(17.5), 2.68, W_R0_S + 0.03), 0.0, "收费处", "02", Color(0.58, 0.18, 0.14))
	var cx := _wx(17.5)
	var cz := W_R0_S + 0.31
	var top_z := cz + 0.16
	# 收费柜台：2 张真实 CC0 金属办公桌拼成 4.2m 柜台
	for i in 2:
		Models.instance("office_desk", room, Vector3(cx - 1.05 + float(i) * 2.1, 0.0, cz),
			0.0, H_COUNTER, 2.1, 0.62)
	B.bench(room, Vector3(cx, 0, _wz(2.8)), 1.2)
	B.box(room, Vector3(0.28, 0.02, 0.32), Vector3(cx + 1.1, H_COUNTER + 0.01, top_z),
		B.m("paper", Color(0.82, 0.76, 0.60), 0.95))


func _build_waiting(room: Node3D, wood: Material, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(3.5), 2.55, W_R4_S + 0.03), 0.0, "候诊区", "03", Color(0.58, 0.18, 0.14))
	for i in 3:
		B.bench(room, Vector3(_wx(2.4), 0, _wz(5.4 + float(i) * 1.2)), 2.6)
	for i in 5:
		var d := B.paper_doll(room, Vector3(_wx(1.3 + float(i) * 0.85), 0, _wz(8.3)), 0.0)
		dolls.append(d)
	var extra := B.paper_doll(room, Vector3(_wx(4.3), 0, _wz(8.3)), PI)
	extra.set_meta("is_extra", true)
	extra.set_meta("base_rot_y", PI)
	dolls.append(extra)
	# 垃圾桶与宣传栏
	Models.instance("trash", room, Vector3(_wx(5.3), 0, _wz(5.6)))
	B.wall_board(room,Vector3(-27.22,1.75,W_R4_S+0.04),1.5,1.0,0,"出诊安排")
	B.vent(room, Vector3(-25.51, 2.95, W_R4_S + 0.03))
	B.fire_extinguisher(room, Vector3(_wx(1.2), 0, _wz(8.0)))

func _build_lobby(room: Node3D, wood: Material, metal: Material) -> void:
	_make_sign(room, Vector3(W_C6_E + 0.03, 2.55, _wz(7.0)), PI / 2.0, "门诊大厅", "总导诊", Color(0.62, 0.20, 0.14))
	# 红布贴 col15 西墙，沿 z 展开 4.0m，不旋转穿墙
	B.red_curtain(room, Vector3(W_C15_W - 0.06, 0.05, _wz(7.0)), 4.0, 2.2)
	# 大厅圆柱（带圆形柱础与柱头，位置居中不挡通道）
	var pillars: Array[Vector2] = [Vector2(8.0, 5.6), Vector2(13.0, 11.0)]
	for p: Vector2 in pillars:
		var x := _wx(p.x); var z := _wz(p.y)
		var stone := B.m("stone", Color(0.24, 0.28, 0.26), 0.95)
		var shaft := B.m("pillar", Color(0.30, 0.34, 0.31), 0.92)
		B.cyl(room, 0.33, 0.20, Vector3(x, 0.10, z), stone, 18)
		B.cyl(room, 0.25, 3.15, Vector3(x, 1.78, z), shaft, 18)
		B.cyl(room, 0.33, 0.16, Vector3(x, 3.42, z), stone, 18)
		B.torus(room, 0.25, 0.018, Vector3(x, 0.36, z), stone)
	var l1 := B.lantern(room, Vector3(_wx(11.5), 2.78, _wz(6.7)))
	var l2 := B.lantern(room, Vector3(_wx(11.5), 2.78, _wz(11.2)))
	lanterns.append(l1); lanterns.append(l2)
	# 地面散落冥币（贴地不穿模）
	var yuan := B.m("money",Color("ae9064"),0.93,0.0,G.paper_tex())
	for i in 9:
		B.box(room, Vector3(0.15, 0.004, 0.085),
			Vector3(0.84+randf()*2.2,0.006,-5.65+randf()*2.65), yuan,
			Vector3(0, randf() * TAU, 0))
	B.wheelchair(room, Vector3(6.48, 0, 12.78), 0.6)
	B.fire_extinguisher(room, Vector3(12.42, 0, _wz(5.5)))

func _build_pharmacy(room: Node3D, wood: Material, metal: Material) -> void:
	var cab_pos := Vector3(_wx(1.35), 0, _wz(11.0))
	# 药柜由背板、侧板、顶板和层板组成，不再用实心立方体吞没药瓶。
	B.box(room, Vector3(0.035, 2.25, 4.4), cab_pos + Vector3(-0.2325, 1.125, 0), wood)
	for end in [-1.0, 1.0]:
		B.box(room, Vector3(0.50, 2.25, 0.035), cab_pos + Vector3(0, 1.125, end * 2.1825), wood)
	B.box(room, Vector3(0.50, 0.04, 4.4), cab_pos + Vector3(0, 2.23, 0), wood)
	for shelf in 4:
		var level := 0.45 + float(shelf) * 0.5
		B.box(room, Vector3(0.465, 0.035, 4.30), cab_pos + Vector3(0.0175, level, 0), wood)
		# 利用已有的实拍消毒瓶与医疗箱模型，按底面锚点摆放在层板上。
		# 保留空隙避免统一阵列及模型互相穿插；尺寸限制在 46.5cm 深的层板内。
		var top := level + 0.0175
		for j in 6:
			var pos := cab_pos + Vector3(0.02, top, -1.72 + float(j) * 0.68)
			Art.stock(room,pos,shelf*6+j)
	var dx := _wx(3.6)
	var dz := _wz(10.8)
	B.desk(room, Vector3(dx, 0, dz), 2.8, 0.8, wood, metal)
	# 桌上：天平、药瓶、配药单、研钵（全部以桌面 H_DESK 为基准）
	Art.scales(room,Vector3(dx-0.87,H_DESK,dz))
	for j in 3:
		Art.vial(room,Vector3(dx+0.7+j*0.2,H_DESK,dz+0.1),j)
	var stone:=B.m("mortar", Color(0.55, 0.56, 0.52), 0.7)
	var bowl:=B.cyl(room,0.094,0.078,Vector3(dx-0.36,H_DESK+0.039,dz+0.11),stone,28)
	(bowl.mesh as CylinderMesh).bottom_radius=0.058
	B.torus(room,0.089,0.009,Vector3(dx-0.36,H_DESK+0.081,dz+0.11),stone)
	B.tube(room,0.018,Vector3(dx-0.34,H_DESK+0.076,dz+0.11),Vector3(dx-0.24,H_DESK+0.194,dz+0.12),stone,16)
	B.vent(room, Vector3(_wx(5.0), 2.95, W_R9_S + 0.03), 0)  # col5 实墙格中心，避开 col3 门洞

func _build_elevator(room: Node3D, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(12.5), 2.78, W_R9_S + 0.03), 0.0, "电梯厅", "B1 / 4F", Color(0.62, 0.42, 0.14))
	# 电梯门贴 row9 南墙面，门框整体外移避免嵌入墙格
	var ex := _wx(11.5); var ez := W_R9_S + 0.16
	var frame_m := P.get_mat("metal", Vector2(3, 3), Color(0.55, 0.60, 0.58))
	shift.lift_gate(room,ex,ez)
	var edge:=B.m("door_trim",Color("838480"),0.47,0.31)
	B.box(room,Vector3(2.46,0.035,0.27),Vector3(ex,0.0175,ez+0.184),edge)
	for z in [0.166,0.211,0.256]:
		B.box(room,Vector3(2.39,0.008,0.015),Vector3(ex,0.036,ez+z),frame_m)
	# 门套（左右立柱 + 顶梁）
	B.box(room, Vector3(0.16, 2.85, 0.22), Vector3(ex - 1.28, 1.42, ez), frame_m)
	B.box(room, Vector3(0.16, 2.85, 0.22), Vector3(ex + 1.28, 1.42, ez), frame_m)
	B.box(room, Vector3(2.72, 0.18, 0.22), Vector3(ex, 2.76, ez), frame_m)
	# 楼层显示屏（03:00 暗红）
	B.box(room, Vector3(0.52, 0.20, 0.06), Vector3(ex, 2.98, ez + 0.06),
		B.m("disp", Color(0.05, 0.05, 0.05), 0.3, 0.04, null, Color(0.9, 0.22, 0.12), 0.9))
	# 按钮面板贴墙（紧贴右门框）
	# 独立三维金属面板、显示窗和凸起按钮，不再用水平放置的贴图平面冒充面板。
	var panel := Node3D.new()
	panel.name = "elevator_physical_panel"
	panel.position = Vector3(ex + 1.52, 1.45, ez + 0.09)
	room.add_child(panel)
	var panel_mat := B.m("elevator_panel_metal", Color(0.28, 0.31, 0.30), 0.48, 0.75)
	var button_mat := B.m("elevator_button_metal", Color(0.58, 0.60, 0.56), 0.42, 0.7)
	var red_button := B.m("elevator_button_red", Color(0.48, 0.08, 0.055), 0.38, 0.25, null, Color(0.65, 0.06, 0.02), 0.35)
	B.box(panel, Vector3(0.34, 0.60, 0.05), Vector3.ZERO, panel_mat)
	B.box(panel, Vector3(0.21, 0.075, 0.012), Vector3(0, 0.23, 0.031), B.m("elevator_screen", Color(0.035, 0.025, 0.025), 0.3, 0.0, null, Color(0.32, 0.035, 0.02), 0.30))
	B.label3d(panel, "03:00", Vector3(0, 0.23, 0.04), 0.0, 0.038, Color(0.94, 0.22, 0.14))
	var floors := ["4F", "3F", "2F", "1F", "B1"]
	for i in floors.size():
		var yy := 0.13 - float(i) * 0.09
		var button:=B.cyl(panel, 0.024, 0.015, Vector3(0.055, yy, 0.034), red_button if i == 0 or i == 4 else button_mat, 20, Vector3(PI / 2, 0, 0))
		if i==0:shift.lift_key=button
		B.label3d(panel, floors[i], Vector3(-0.055, yy, 0.032), 0.0, 0.035, Color(0.92, 0.88, 0.76))
	B.light(room, Vector3(ex + 1.62, 1.5, ez + 0.25), Color(0.9, 0.22, 0.14), 0.16, 1.7)
	# 候梯长椅与垃圾桶
	B.bench(room, Vector3(_wx(13.2), 0, _wz(12.0)), 1.5)
	Models.instance("trash", room, Vector3(_wx(9.7), 0, _wz(12.0)))

func _build_guard_room(room: Node3D, wood: Material, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(19.5), 2.55, W_R9_S + 0.03), 0.0, "值班室", "05", Color(0.14, 0.42, 0.36))
	var dx := _wx(18.5)
	var dz := _wz(10.5)
	B.desk(room, Vector3(dx, 0, dz), 2.2, 0.85, wood, metal)
	Models.instance("desk_lamp", room, Vector3(dx + 0.75, H_DESK, dz))
	B.light(room, Vector3(dx + 0.75, 1.15, dz), Color(1.0, 0.78, 0.48), 0.52, 2.86)
	# 桌上：对讲机、登记本、茶杯（以桌面 H_DESK 为基准）
	B.box(room, Vector3(0.10, 0.22, 0.06), Vector3(dx - 0.94, H_DESK + 0.11, dz),
		B.m("radio", Color(0.12, 0.13, 0.14), 0.6))
	B.cyl(room, 0.004, 0.20, Vector3(dx - 0.94, H_DESK + 0.32, dz), metal, 6)
	Models.instance("binder", room, Vector3(dx - 0.25, H_DESK, dz + 0.1), 0.2, 0.06)
	B.wall_board(room,Vector3(28.85,1.75,W_R9_S+0.04),1.5,0.88,0,"七月夜班表")
	B.cabinet(room, Vector3(_wx(19.7), 0, _wz(12.0)), 0.9, 1.9, 0.45, Color(0.18, 0.24, 0.22))
	B.bed(room, Vector3(_wx(19.7), 0, _wz(11.0)), 0.0)

func _build_treatment(room: Node3D, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(19.0), 2.55, W_R4_S + 0.03), 0.0, "处置室", "06", Color(0.30, 0.34, 0.32))
	var dx := _wx(18.5)
	var dz := _wz(6.1)
	B.desk(room, Vector3(dx, 0, dz), 1.7, 0.75, metal, metal)
	B.box(room, Vector3(0.66, 0.035, 0.46), Vector3(dx, H_DESK + 0.0175, dz),
		B.m("steel", Color(0.62, 0.66, 0.64), 0.35, 0.75))
	for j in 3:
		Art.vial(room,Vector3(dx-0.69+j*0.14,H_DESK,dz+0.08),j)
	B.sink(room, Vector3(31.61, 0, _wz(8.0)), -PI/2)
	B.cabinet(room, Vector3(_wx(18.0), 0, _wz(8.2)), 1.0, 1.8, 0.45, Color(0.26, 0.30, 0.28))
	B.vent(room, Vector3(29.5, 2.95, W_R4_S + 0.03), 0)

func _build_emergency(room: Node3D, metal: Material) -> void:
	_make_sign(room, Vector3(_wx(13.0), 2.55, W_R13_N + CELL + 0.03), 0.0, "急诊通道", "住院楼 A 栋", Color(0.14, 0.42, 0.36))
	stretcher_node = B.stretcher(room, Vector3(_wx(11.5),0,21.68))
	stretcher_node.rotation.y=PI/2
	var alarm_pos:=Vector3(3.2,2.66,22.29)
	B.box(room,Vector3(0.33,0.14,0.20),alarm_pos,B.m("emergency_red",Color("7b1c13"),0.4,0,null,Color("ff3214"),1.28))
	B.light(room,alarm_pos+Vector3.FORWARD*0.17,Color("ff3722"),0.42,3.21)
	B.wheelchair(room, Vector3(-8.02, 0, 19.94), 0.3)
	B.fire_extinguisher(room, Vector3(14.4, 0, 21.97))

func _build_hospital_details(room: Node3D, metal: Material) -> void:
	# 入口两侧留出轮椅回转位
	for x in [-9.48,8.36]:
		Models.instance("bench",room,Vector3(x,0,2.68),PI,0.82,2.48,0.53)
	# 饮水机
	var wg := Node3D.new()
	wg.position = Vector3(-9.06,0,-8.94)
	room.add_child(wg)
	B.cyl(wg, 0.21, 1.05, Vector3(0, 0.52, 0), B.m("white", Color(0.78, 0.80, 0.76), 0.45), 16)
	B.cyl(wg, 0.14, 0.42, Vector3(0, 1.26, 0), B.m("water", Color(0.55, 0.72, 0.78), 0.25, 0.0, null, Color(0.12, 0.25, 0.30), 0.2), 12)
	B.box(wg, Vector3(0.12, 0.04, 0.08), Vector3(0, 0.72, 0.22), metal)
	for h in [0.035,0.90,1.035,1.13,1.40]:
		B.cyl(wg,0.216 if h<=1.05 else 0.145,0.026,Vector3.UP*h,metal,28)
	B.cyl(wg,0.018,0.075,Vector3(0,0.69,0.246),metal,16)
	B.box(wg,Vector3(0.226,0.023,0.103),Vector3(0,0.477,0.241),metal)
	B.label3d(wg,"饮用水",Vector3(0,0.823,0.217),0,0.05,Color("263e3b"))
	# 走廊两侧公告栏与设备（贴墙表面）
	# W_R4_S 面实墙格为 col12/13（x 3.2..9.6），旧 _wx(11.5)=3.2 是 col11 门洞边界，
	# 挂件会一半悬空；这一段按上/中/下三层错开排布，互不遮挡（详见 _wall_mount_specs 注释）。
	B.wall_board(room, Vector3(4.53, 1.59, W_R4_S + 0.03), 1.6, 1.0)
	B.wall_board(room, Vector3(-7.4, 1.47, W_R9_S + 0.04), 1.4, 0.9, 0)
	B.vent(room, Vector3(4.40, 2.95, W_R4_S + 0.03))
	B.vent(room, Vector3(-7.4, 2.95, W_R9_S + 0.03), 0)
	# 病房元素：处置室加病床与床头柜、帘子、输液袋
	B.bed(room, Vector3(_wx(19.2), 0, _wz(7.6)), 0.0)
	B.bedside_table(room, Vector3(_wx(18.3), 0, _wz(7.6)))
	B.iv_bag(room, Vector3(_wx(19.8), 0, _wz(7.4)))
	B.curtain_rail(room, Vector3(26.52, 2.55, 0.44), 2.8, "z")
	# 挂号处加货架与监控屏（监控屏落在柜台后缘）
	B.shelf_unit(room, Vector3(_wx(7.0), 0, _wz(2.0)), 1.3, 1.8, PI)
	# 药房加货架
	B.shelf_unit(room, Vector3(-14.6, 0, 15.58), 1.5, 1.9, PI)
	# 值班室加监控墙与值班表（壁挂）
	B.box(room,Vector3(1.34,0.04,0.2),Vector3(17.33,1.32,6.5),metal)
	B.monitor(room, Vector3(17.0, 1.35, W_R9_S + 0.083), 0.0)
	B.monitor(room, Vector3(17.66, 1.35, W_R9_S + 0.083), 0.0)
	B.wall_board(room, Vector3(_wx(18.5), 1.65, W_R13_N - 0.03), 1.2, 0.8,PI)
	# 电梯厅加指示牌与垃圾桶
	B.wall_board(room, Vector3(_wx(11.5), 1.8, W_R13_N - 0.03), 1.0, 0.7,PI)
	B.fire_extinguisher(room, Vector3(9.21, 0, 15.61))
	# 候诊区加宣传栏
	B.wall_board(room, Vector3(_wx(3.5), 1.7, W_R4_S + 0.03), 1.5, 0.9)
	# 急诊通道加帘子与输液架
	B.curtain_rail(room, Vector3(-5.2, 2.55, 19.52), 2.4, "x")
	B.iv_bag(room, Vector3(10.4, 0, 21.92))
	# 天花板喷淋 / 烟感 / 安全出口灯
	for p in [[3.0, 2.5], [11.5, 7.0], [18.0, 7.0], [3.5, 11.5], [11.5, 11.5], [18.5, 11.5], [11.5, 14.0]]:
		B.sprinkler(room, Vector3(_wx(float(p[0])), 3.44, _wz(float(p[1]))))
	for p in [[7.0, 7.0], [13.0, 7.0], [11.5, 10.0], [3.5, 7.0]]:
		B.smoke_detector(room, Vector3(_wx(float(p[0])), 3.44, _wz(float(p[1]))))
	B.exit_sign(room, Vector3(8.60, 3.02, W_R4_S + 0.03))
	B.exit_sign(room, Vector3(0.0, 2.85, W_R15_N - 0.03), PI)
	B.exit_sign(room, Vector3(_wx(9.0), 2.85, W_R13_N - 0.03),PI)
	# 墙上停摆的时钟（03:00）
	B.wall_clock(room, Vector3(_wx(12.5), 2.48, W_R4_S + 0.03))
	B.wall_clock(room, Vector3(-21.12, 2.55, W_R4_S + 0.03))

func _build_hospital_props(room: Node3D, metal: Material) -> void:
	# 消防栓箱（贴走廊墙，红漆铁箱 + 玻璃门 + 水带卷）
	var red := B.m("hydrant_red", Color(0.52, 0.08, 0.06), 0.55, 0.35)
	var glass := B.m("hydrant_glass", Color(0.10, 0.14, 0.14), 0.15, 0.25)
	var hose := B.m("hose", Color(0.62, 0.58, 0.48), 0.95)
	for spec in [[8.68, W_R4_S + 0.09], [8.27, W_R9_S + 0.09]]:
		var g := Node3D.new()
		g.position = Vector3(_wx(float(spec[0])), 0.0, float(spec[1]))
		room.add_child(g)
		B.box(g, Vector3(0.72, 0.92, 0.14), Vector3(0, 0.62, 0), red)
		B.box(g, Vector3(0.62, 0.78, 0.02), Vector3(0, 0.62, 0.075), glass)
		B.torus(g, 0.18, 0.04, Vector3(0, 0.62, 0.083), hose, Vector3(PI / 2, 0, 0))
		B.label3d(g, "消火栓", Vector3(0, 1.16, 0.05), 0.0, 0.09, Color(0.85, 0.22, 0.16))
	# 大厅导诊台：真实 CC0 服务台模型 + 贴立面的中文台牌
	var gx := _wx(10.2); var gz := _wz(7.3)
	Models.instance("office_desk", room, Vector3(gx, 0.0, gz), 0.0, 0.96, 1.90, 0.62)
	B.box(room, Vector3(1.50, 0.30, 0.02), Vector3(gx, 0.62, gz + 0.32),
		B.m("guide_plate", Color(0.10, 0.16, 0.14), 0.6))
	B.label3d(room, "导 诊 台", Vector3(gx, 0.62, gz + 0.34), 0.0, 0.10, Color(0.92, 0.88, 0.76))
	# 候诊区叫号屏（贴墙）
	var scr := Node3D.new()
	scr.position = Vector3(-19.5, 2.15, W_R4_S + 0.04)
	room.add_child(scr)
	B.box(scr, Vector3(0.96, 0.48, 0.05), Vector3.ZERO, B.m("tv_frame", Color(0.06, 0.07, 0.07), 0.5, 0.3))
	B.box(scr, Vector3(0.88, 0.40, 0.056), Vector3.ZERO,
		B.m("tv_screen", Color(0.02, 0.08, 0.05), 0.2, 0.1, null, Color(0.06, 0.28, 0.14), 0.4))
	B.label3d(scr, "03:00  停诊", Vector3(0, 0, 0.06), 0.0, 0.085, Color(0.30, 0.92, 0.48))
	# 污物桶（带盖与踏板）与处置室拖把池
	for p in [Vector3(11.9, 0, 2.6), Vector3(17.48,0,2.67)]:
		var bin := Node3D.new()
		bin.position = p
		room.add_child(bin)
		B.cyl(bin, 0.18, 0.58, Vector3(0, 0.29, 0), B.m("bin", Color(0.24, 0.34, 0.30), 0.65), 12)
		B.cyl(bin, 0.195, 0.05, Vector3(0, 0.60, 0), B.m("bin_lid", Color(0.18, 0.22, 0.20), 0.6), 12)
		B.box(bin, Vector3(0.10, 0.025, 0.08), Vector3(0, 0.04, 0.18), metal)
	B.sink(room, Vector3(31.61, 0, _wz(6.2)), -PI/2)
	# 走廊墙角护角与科室小门牌
	for p in [[7.52, W_R4_S + 0.03], [13.48, W_R4_S + 0.03], [7.52, W_R9_S + 0.03], [13.48, W_R9_S + 0.03]]:
		B.box(room, Vector3(0.06, 1.20, 0.04), Vector3(_wx(float(p[0])), 0.60, float(p[1])),
			B.m("corner_guard", Color(0.36, 0.40, 0.38), 0.55, 0.2))
	var dir_signs := [
		["← 挂号处   候诊区", _wx(8.0), 2.15, W_R4_S + 0.04],
		["收费处   处置室 →", _wx(13.0), 2.35, W_R4_S + 0.04],
		["← 急诊通道   住院楼 A 栋", _wx(12.5), 2.15, W_R9_S + 0.04],
	]
	for ds: Array in dir_signs:
		var sg := Node3D.new()
		sg.position = Vector3(float(ds[1]), float(ds[2]), float(ds[3]))
		room.add_child(sg)
		B.box(sg, Vector3(1.85, 0.32, 0.022), Vector3.ZERO, B.m("dir_board", Color(0.14, 0.34, 0.30), 0.65))
		B.label3d(sg, str(ds[0]), Vector3(0, 0, 0.016), 0.0, 0.095, Color(0.94, 0.92, 0.84))

func _wall_tag(room: Node3D, text: String, pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos; g.rotation.y = rot_y
	room.add_child(g)
	B.box(g, Vector3(0.94, 0.26, 0.02), Vector3.ZERO, B.m("wall_tag_bg", Color(0.16, 0.36, 0.32), 0.6))
	B.label3d(g, text, Vector3(0, 0, 0.016), 0.0, 0.085, Color(0.95, 0.94, 0.88))

func _build_hospital_dressing(room: Node3D, metal: Material) -> void:
	# 走廊医院公告栏（带真实中文标题与告示纸）
	B.wall_board(room, Vector3(_wx(8.0), 1.55, W_R4_S + 0.045), 1.45, 0.88, 0.0, "就诊须知")
	B.wall_board(room, Vector3(_wx(13.0), 1.55, W_R4_S + 0.045), 1.35, 0.85, 0.0, "门诊时间")
	B.wall_board(room, Vector3(_wx(12.5), 1.55, W_R9_S + 0.045), 1.40, 0.85, 0.0, "安静 禁烟")
	B.wall_board(room, Vector3(W_C6_E + 0.045, 1.55, _wz(6.5)), 1.45, 0.90, PI / 2.0, "楼层索引")
	B.wall_board(room, Vector3(W_C15_W - 0.045, 1.55, -7.75), 1.35, 0.85, -PI / 2.0, "消毒制度")
	B.wall_board(room, Vector3(24.72, 1.55, W_R4_S + 0.045), 1.15, 0.72, 0.0, "处置制度")
	# 消火栓箱与配电箱
	B.utility_box(room, Vector3(-4.12, 1.50, W_R4_S + 0.09), 0.0, true)
	B.utility_box(room, Vector3(_wx(13.0), 1.50, W_R9_S + 0.09), 0.0, true)
	B.utility_box(room, Vector3(W_C15_W - 0.09, 1.50, 1.64), -PI / 2.0, false)
	B.utility_box(room, Vector3(_wx(15.0), 1.50, W_R13_N + CELL + 0.09), 0.0, false)
	# 药房玻璃药品柜与调剂推车
	B.medicine_cabinet(room, Vector3(_wx(2.0), 0, W_R13_N - 0.33), PI)
	B.medicine_cabinet(room, Vector3(_wx(3.4), 0, W_R13_N - 0.33), PI)
	B.treatment_cart(room, Vector3(-18.26, 0, 9.21), 0.0)
	# 处置室药柜与治疗推车
	B.medicine_cabinet(room, Vector3(23.36, 0, W_R4_S + 0.33), 0.0)
	B.treatment_cart(room, Vector3(_wx(17.2), 0, _wz(7.4)), 0.2)
	# 候诊区输液架
	B.iv_bag(room, Vector3(_wx(4.8), 0, _wz(6.0)))
	# 医院小标牌（功能分区标识，提升空间辨识度）
	_wall_tag(room, "候 梯 区", Vector3(8.7, 2.05, W_R9_S + 0.04), 0.0)
	_wall_tag(room, "轮 椅 借 用", Vector3(-7.4, 2.05, W_R9_S + 0.04), 0.0)
	_wall_tag(room, "护 士 站", Vector3(W_C6_E + 0.04, 2.05, _wz(8.0)), PI / 2.0)
	_wall_tag(room, "处 方 窗 口", Vector3(-25.1, 2.34, W_R13_N - 0.04), PI)
	_wall_tag(room, "抢 救 通 道", Vector3(_wx(9.0), 2.05, W_R13_N + CELL + 0.04), 0.0)
	# 壁挂手消液架（走廊两侧）
	for spec in [[-6.26, 1.42, W_R4_S + 0.05, 0.0], [8.7, 1.42, W_R9_S + 0.05, 0.0]]:
		var hd := Node3D.new()
		hd.position = Vector3(float(spec[0]), float(spec[1]), float(spec[2]))
		hd.rotation.y = float(spec[3])
		room.add_child(hd)
		B.box(hd, Vector3(0.20, 0.06, 0.09), Vector3(0, -0.10, 0), metal)
		B.cyl(hd, 0.045, 0.18, Vector3(0, 0, 0.04),
			B.m("hand_san", Color(0.82, 0.86, 0.82), 0.3), 10)
		B.box(hd, Vector3(0.03, 0.06, 0.04), Vector3(0, 0.11, 0.04), metal)

# ---- 门诊大厅还原：参照 90 年代国内门诊楼资料 ----
# 资料要点：大厅设"门诊布局示意图"与问事处/导诊台；挂号与收费分开的木质小窗口；
# 一排排彩色候诊坐椅；中心服务台备轮椅、担架、拐杖；导医备担架、开水桶、口杯；
# 水磨石地面、白壁 + 青绿墙裙、叫号显示屏与年代标语横幅。
func _waiting_row(room: Node3D, pos: Vector3, rot_y: float) -> void:
	# 真实 CC0 三联候诊椅（Poly Haven 1K PBR 模型），混搭塑料椅与木椅制造年代色彩
	var g := Node3D.new()
	g.position = pos; g.rotation.y = rot_y
	room.add_child(g)
	Art.seats(g,Vector3.ZERO,0)

func _queue_post(room: Node3D, pos: Vector3, metal: Material) -> void:
	var base:=B.cyl(room,0.123,0.034,pos+Vector3.UP*0.017,metal,24)
	base.set_meta("footprint",AABB(Vector3(-0.11,0,-0.11),Vector3(0.22,0.9,0.22)))
	B.cyl(room, 0.032, 0.88, pos + Vector3(0, 0.44, 0), metal, 10)
	B.torus(room, 0.105, 0.018, pos + Vector3(0, 0.03, 0), metal)
	# 柱顶挂扣球：绒布绳挂在这里，绳端不再插进柱身
	B.sph(room, 0.05, pos + Vector3(0, 0.86, 0),
		B.m("post_cap", Color(0.44, 0.46, 0.44), 0.42, 0.55))

func _potted_plant(room: Node3D, pos: Vector3) -> void:
	var g := Node3D.new()
	g.position = pos
	g.set_meta("footprint",AABB(Vector3(-0.20,0,-0.20),Vector3(0.4,0.9,0.4)))
	room.add_child(g)
	B.cyl(g, 0.20, 0.34, Vector3(0, 0.17, 0), B.m("plant_pot", Color(0.46, 0.26, 0.18), 0.9), 12)
	B.cyl(g, 0.175, 0.03, Vector3(0, 0.34, 0), B.m("plant_soil", Color(0.16, 0.13, 0.10), 0.98), 12)
	# 细茎和分散的叶片代替单一绿色球体；保留盆栽原位置及碰撞占位。
	var stem := B.m("plant_stem", Color(0.22, 0.28, 0.16), 0.95)
	var leaves := [B.m("plant_leaf_dark", Color(0.12, 0.24, 0.12), 0.82), B.m("plant_leaf_light", Color(0.22, 0.34, 0.16), 0.85)]
	B.cyl(g, 0.016, 0.42, Vector3(0, 0.55, 0), stem, 10)
	for i in 14:
		var angle := float(i) * 2.4
		var y := 0.46 + float(i % 5) * 0.073
		var start := Vector3(0, y, 0)
		var end := Vector3(cos(angle) * 0.23, y + 0.14, sin(angle) * 0.23)
		B.tube(g, 0.004, start, end, stem, 6)
		var leaf := B.sph(g, 1.0, end, leaves[i % 2], Vector3(0.055, 0.015, 0.14))
		leaf.rotation = Vector3(-0.28, -angle + PI / 2.0, 0.0)

func _build_lobby_dressing(room: Node3D, metal: Material) -> void:
	# 大厅中央保持通行，左右按诊区成组设置候诊位。
	for x in [-6.05,-3.95,5.32,7.42]:
		for z in [-5.21,-3.48]:
			_waiting_row(room,Vector3(x,0,z),PI)
	for x in [-6.05,-3.95,5.32,7.42]:
		_waiting_row(room,Vector3(x,0,0.44),PI)
	# ② 排队一米线：独立栏杆柱 + 贴地红色一米线（资料：挂号收费窗口外排起长队）
	# 不设悬空长绳：沿绳方向俯视时细绳会投影成贯穿画面的直线并正好穿过柱身与底座环，
	# 视觉上就是"红线穿模"；改为贴地排队线，柱身不再被任何线贯穿。
	var post_z := [-2.0, -2.0, -2.0, -2.0]
	for i in 4:
		_queue_post(room, Vector3(-3.2 + float(i) * 2.0, 0, post_z[i]), metal)
	var line_mat := B.m("queue_line", Color(0.52, 0.13, 0.11), 0.95)
	B.box(room, Vector3(7.9, 0.003, 0.035), Vector3(0.0, 0.006, -2.20), line_mat)
	for i in 4:
		B.box(room, Vector3(0.035, 0.008, 0.26),
			Vector3(-3.2 + float(i) * 2.0, 0.006, -2.34), line_mat)
	# ③ 门诊布局示意图（资料：1982 年门诊大厅设"门诊布局示意图"）
	# 挂装位置必须落在 row9 的连续实墙格 col11..col16（x 0..19.2）内；
	# col9/col10 是通道门洞，旧位置 x=0 使左半块板与横幅悬在门洞上，视觉上就是"墙上位置不对"。
	var mount_x := _wx(11.5)   # x=3.2，正对出生点，整块板与横幅都压在实墙上
	var map_z := W_R9_N_FACE - 0.06
	var zones := [
		["挂号处", -0.80, 0.16, Color(0.20, 0.44, 0.38)],
		["收费处", 0.05, 0.16, Color(0.48, 0.24, 0.18)],
		["药  房", 0.90, 0.16, Color(0.26, 0.40, 0.46)],
		["候诊区", -0.80, -0.24, Color(0.42, 0.44, 0.24)],
		["电梯厅", 0.05, -0.24, Color(0.36, 0.34, 0.40)],
		["急诊通道", 0.90, -0.24, Color(0.46, 0.28, 0.24)]
	]
	B.lobby_map_board(room, Vector3(mount_x, 1.85, map_z), 2.70, 1.40, PI, "门诊布局示意图", zones)
	# ④ 年代标语横幅（90 年代医院文明行医标语）：布质卷轴，贴同一段实墙
	B.cloth_banner(room, Vector3(mount_x, 2.95, map_z - 0.01), 4.60, 0.44, PI, "文明行医   患者至上")
	# ⑤ 开水桶与口杯（资料：导医人员备担架、开水桶、口杯）
	var wb := Node3D.new()
	wb.position = Vector3(11.6, 0, -8.4)
	room.add_child(wb)
	B.cyl(wb, 0.22, 0.72, Vector3(0, 0.40, 0), B.m("water_tank", Color(0.62, 0.66, 0.64), 0.42, 0.6), 14)
	B.cyl(wb, 0.235, 0.05, Vector3(0, 0.78, 0), B.m("water_lid", Color(0.40, 0.44, 0.42), 0.5, 0.5), 14)
	B.box(wb, Vector3(0.09, 0.045, 0.13), Vector3(0, 0.46, 0.235), metal)
	for i in 3:
		B.cyl(wb, 0.038, 0.085, Vector3(-0.09 + float(i) * 0.09, 0.848, 0.0),
			B.m("cup", Color(0.90, 0.90, 0.86), 0.55), 8)
	B.wheelchair(room, Vector3(10.4, 0, -7.6), 0.3)
	# ⑥ 意见箱（贴北墙）
	var sb := Node3D.new()
	sb.position = Vector3(-3.5, 1.30, W_R4_S + 0.07)
	room.add_child(sb)
	B.box(sb, Vector3(0.34, 0.44, 0.16), Vector3.ZERO, B.m("suggest_box", Color(0.16, 0.36, 0.32), 0.7))
	B.box(sb, Vector3(0.22, 0.018, 0.01), Vector3(0, 0.12, 0.085), B.m("suggest_slot", Color(0.05, 0.06, 0.06), 0.9))
	B.label3d(sb, "意见箱", Vector3(0, -0.07, 0.086), 0.0, 0.065, Color(0.94, 0.93, 0.86))
	# ⑦ 盆栽与地面引导线（资料：地上摆鲜花；地面为水磨石，按米分隔）
	_potted_plant(room, Vector3(-7.2, 0, 1.9))
	_potted_plant(room, Vector3(10.6, 0, 1.9))
	var line_y := B.m("floor_line_y", Color(0.62, 0.56, 0.28), 0.95)
	var line_w := B.m("floor_line_w", Color(0.78, 0.78, 0.70), 0.95)
	B.box(room, Vector3(15.0, 0.008, 0.06), Vector3(0.5, 0.003, -2.0), line_y)
	B.box(room, Vector3(0.06, 0.004, 10.0), Vector3(4.97, 0.0025, -3.0), line_w)
	# ⑧ 局部暖光：导诊台与候诊区，制造层次而非整体提亮
	
# 空气中极淡的悬浮微尘：加色混合、无光照、不投影，只在灯与手电的光柱里
# 隐约可见；暗部不会出现"星星点点"的廉价噪点。世界坐标，不跟随视角。
func _air_dust(parent:Node3D)->void:
	var dust:=GPUParticles3D.new()
	dust.name="air_dust"
	dust.amount=220
	dust.lifetime=14.0
	dust.preprocess=7.0
	dust.local_coords=false
	dust.visibility_aabb=AABB(Vector3(-38,-1,-28),Vector3(76,6,56))
	var pm:=ParticleProcessMaterial.new()
	pm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents=Vector3(34.0,1.35,24.0)
	pm.direction=Vector3(0,1,0)
	pm.spread=180.0
	pm.gravity=Vector3(0,-0.006,0)
	pm.initial_velocity_min=0.006
	pm.initial_velocity_max=0.022
	pm.scale_min=0.5
	pm.scale_max=1.0
	pm.color=Color(0.82,0.84,0.76,0.35)
	dust.process_material=pm
	var quad:=QuadMesh.new()
	quad.size=Vector2(0.016,0.016)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo=true
	mat.albedo_color=Color(0.85,0.87,0.78,0.12)
	quad.material=mat
	dust.draw_pass_1=quad
	dust.position=Vector3(0,1.7,0)
	parent.add_child(dust)

func _power(fixture:Node3D,scale_factor:float)->void:
	var watts:float=fixture.get_meta("watts")
	var light:SpotLight3D=fixture.get_meta("light")
	var tube:MeshInstance3D=fixture.get_meta("tube")
	if bool(fixture.get_meta("broken", false)):
		scale_factor=0.0
	if _lamp_fx.has(fixture):
		var st:Dictionary=_lamp_fx[fixture]
		var k:float=clampf(float(st.t)/float(st.dur),0.0,1.0)
		var ph:float=float(st.seed)+float(st.t)*38.0
		var mult:=1.0
		if int(st.mode)==2:
			mult=1.0 if sin(ph)>0.25 and k>0.35 else (0.42 if sin(ph*2.3)>0.0 else 0.04)
			if k<0.24:mult=0.03
		else:
			mult=1.0 if sin(ph)>-0.15 else 0.12
			if sin(ph*0.37)>0.72:mult=0.05
		scale_factor*=mult
	var dim:=scale_factor if lights_on and watts>0.0 else 0.0
	light.light_energy=watts*dim*5.7
	var fill:OmniLight3D=fixture.get_meta("fill")
	fill.light_energy=watts*dim*0.32
	# 手机端灯盘只留顶部 SpotLight；关掉每盏灯的补光 OmniLight（-22 盏可见灯）。
	fill.visible=dim>0.004 and not phone
	light.visible=dim>0.004
	tube.material_override.emission_energy_multiplier=dim*1.92

func _build_lights_and_switches(room: Node3D) -> void:
	# 坐标以米为单位。各灯盘吸附到吊顶 600 mm 方格中心，灭灯保留实体。
	var circuits:=[
		[-28,-19,0.0],[-22,-20,0.98],[-16,-18,0.47],[0,-18,0.70],
		[16,-18,0.0],[22,-20,0.76],[28,-18,0.0],
		[-28,-6,0.48],[-23,-6,0.0],[-20,0,0.68],
		[-8,-5,0.83],[0,-6,0.58],[8,-5,0.60],[-8,0,0.0],[8,0,0.0],
		[18,-6,0.51],[25,-4,0.94],[29,0,0.0],
		[-27,11,0.77],[-22,11,0.35],[-17,11,0.0],
		[-5,11,0.54],[5,9,0.28],[18,12,0.0],[25,11,0.0],[29,13,0.42],
		[-26,20.8,0.71],[-14,20.8,0.0],[-3,20.8,0.72],[8,20.8,0.0],[17,20.8,0.80],[26,20.8,0.0]]
	for i in circuits.size():
		var spec:Array=circuits[i]
		var x:=snappedf(float(spec[0])+34.9,0.6)-34.9
		var z:=snappedf(float(spec[1])+25.3,0.6)-25.3
		var level:float=spec[2]
		var fixture:=B.ceiling_lamp(room,Vector3(x,3.465,z),i in [9,24,28],level>0)
		fixture.set_meta("watts",level)
		room_lamps.append(fixture)
		if level>0 and fixture.get_meta("flicker"):flicker_lamps.append(fixture)
		_power(fixture,1.0)

	# 三处墙壁灯开关（可交互，贴墙表面）
	var sw_specs := [
		[Vector3(1.07, 1.35, W_R9_S + 0.04), 0.0],
		[Vector3(_wx(16.0) - CELL * 0.5 + 0.03, 1.35, -8.8), PI / 2.0],
		[Vector3(W_C6_E + 0.03, 1.35, -8.8), PI / 2.0]
	]
	for s: Array in sw_specs:
		var sw := B.wall_switch(room, s[0], float(s[1]))
		switch_nodes.append(sw)
		switches.append({"pos": s[0], "node": sw})

func _add_interact(c: float, r: float, id: String, title: String, text: String, hint: String, kind: String = "doc", requires: String = "", once: bool = false, scare_msg: String = "") -> void:
	interactables.append({
		"cell": Vector2i(int(c), int(r)), "pos": Vector3(_wx(c), 1.0, _wz(r)),
		"id": id, "title": title, "text": text, "hint": hint,
		"kind": kind, "requires": requires, "once": once, "scare_msg": scare_msg,
		"taken": false, "node": null
	})

func _build_night_guides(room: Node3D) -> void:
	# 暗场导向：走廊尽头、后廊门前与西侧候诊翼保留极弱冷色补光，
	# 不开手电也能辨认方向与门洞，同时不破坏灯笼/应急灯的明暗层次。
	var guides := [
		[Vector3(-30.4, 2.35, 20.8), 0.34, 6.5],
		[Vector3(30.4, 2.35, 20.8), 0.34, 6.5],
		[Vector3(-1.6, 2.55, 15.9), 0.30, 5.5],
		[Vector3(-29.4, 2.35, -3.2), 0.26, 5.2],
	]
	for g in guides:
		var ol := OmniLight3D.new()
		ol.name = "night_guide"
		ol.position = g[0]
		ol.light_color = Color("9fb7b8")
		ol.light_energy = g[1]
		ol.omni_range = g[2]
		ol.omni_attenuation = 1.6
		ol.light_specular = 0.12
		ol.shadow_enabled = false
		room.add_child(ol)
	_guide = OmniLight3D.new()
	_guide.name = "guide_beacon"
	_guide.light_color = Color("ffcf8a")
	_guide.light_energy = 0.0
	_guide.omni_range = 1.55
	_guide.omni_attenuation = 1.6
	_guide.light_specular = 0.15
	_guide.shadow_enabled = false
	_guide.visible = false
	room.add_child(_guide)


func _build_indicators(room: Node3D) -> void:
	# 1.12 暗场里的微弱指示灯：应急出口/门禁牌自发光 + 两盏极弱冷光，不抢灯笼与手电。
	var specs := [
		[Vector3(1.6, 2.46, -9.52), Color("4fd08a"), false, "安全出口"],
		[Vector3(-26.6, 2.38, 4.72), Color("e0673f"), true, "药房"],
		[Vector3(-3.7, 2.52, 16.03), Color("4fd08a"), true, "后廊"],
		[Vector3(22.4, 2.42, 4.72), Color("e0673f"), false, "值班室"],
		[Vector3(-22.0, 2.46, -9.52), Color("4fd08a"), false, ""],
		[Vector3(22.4, 2.46, -22.3), Color("4fd08a"), false, ""],
	]
	for s in specs:
		_make_indicator(room, s[0], s[1], bool(s[2]), str(s[3]))

func _make_indicator(room: Node3D, pos: Vector3, col: Color, with_light: bool, text: String) -> void:
	var g := Node3D.new()
	g.position = pos
	room.add_child(g)
	var m := B.m("indicator_%d" % _indicator_mats.size(), Color(col.r * 0.35, col.g * 0.35, col.b * 0.35), 0.45, 0.05, null, col, 1.35)
	_indicator_mats.append(m)
	B.box(g, Vector3(0.30, 0.115, 0.035), Vector3.ZERO, m)
	B.box(g, Vector3(0.335, 0.15, 0.018), Vector3(0, 0, -0.022), B.m("indicator_frame", Color(0.10, 0.12, 0.12), 0.6, 0.2))
	if text != "":
		B.label3d(g, text, Vector3(0, 0, 0.024), 0, 0.052, Color(0.92, 0.96, 0.9))
	if with_light:
		var l := B.light(g, Vector3(0, -0.06, 0.16), col, 0.17, 2.6)
		l.shadow_enabled = false
		l.light_specular = 0.08
		_indicator_lights.append({"light": l, "base": 0.17, "phase": float(_indicator_lights.size()) * 1.7})

func _spark(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.name = "spark"
	l.light_color = Color("ffd9a0")
	l.light_energy = 4.2
	l.omni_range = 4.6
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)

# 让离 pos 最近的一盏亮着的顶灯闪烁或炸裂；burst=true 时熄掉并留下火花。
func horror_flicker(pos: Vector3, duration: float = 1.6, burst: bool = false) -> void:
	if not lights_on:
		return
	var best: Node3D = null
	var bd := 999.0
	for l in room_lamps:
		if float(l.get_meta("watts", 0.0)) <= 0.0 or bool(l.get_meta("broken", false)) or _lamp_fx.has(l):
			continue
		var d: float = l.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = l
	if best == null:
		return
	_lamp_fx[best] = {"t": duration, "dur": duration, "mode": 2 if burst else 1, "seed": randf() * 12.0}
	if burst:
		audio.at("extra_glass", best.global_position, 0.92)
		_spark(best.global_position + Vector3(0, -0.15, 0))
	_power(best, 1.0)

func _reset_lamp_fx() -> void:
	_lamp_fx.clear()
	for l in room_lamps:
		l.set_meta("broken", false)
		_power(l, 1.0)

func _apply_story_setup() -> void:
	for it in interactables:
		var id := str(it["id"])
		if UNLOCK.has(id):
			it["unlock"] = UNLOCK[id]
		if OBSERVE_TEXT.has(id):
			it["observe"] = String(OBSERVE_TEXT[id])
			it["once"] = true

func _unlocked(ref: Dictionary) -> bool:
	var req: Array = ref.get("unlock", [])
	for r in req:
		var s := String(r)
		if s.begins_with("f:"):
			if not flags.has(s.substr(2)):
				return false
		elif s.begins_with("d:"):
			var did := s.substr(2)
			if not doors.has(did) or not bool(doors[did].get("open", false)):
				return false
		elif s.begins_with("c:"):
			if not collected.has(s.substr(2)):
				return false
	return true

func _refresh_gates() -> void:
	calls.refresh(flags)
	equipment.refresh(flags)
	for it in interactables:
		var ok := _unlocked(it)
		var vis := ok and not bool(it.get("taken", false))
		if it.has("observe") and flags.has(str(it["id"])):
			vis = true
		var node = it.get("node", null)
		if node != null and is_instance_valid(node):
			node.visible = vis
	_sync_puzzle_visuals()

func _narrate(id: String) -> void:
	if signal_narrate != null:
		signal_narrate.call(id)

func _queue_fx(id: String, delay: float, fn: Callable) -> void:
	for ev in _event_timers:
		if str(ev.id) == id:
			return
	_event_timers.append({"id": id, "t": delay, "fn": fn})

func _fx_rx_drop() -> void:
	horror.drop(Vector3(-22.2, 1.18, 10.0), "tray", "extra_clatter")
	audio.at("extra_whisper", Vector3(-22.2, 1.55, 10.1), 0.55, 120)
	horror_flicker(Vector3(-22.2, 3.2, 10.3), 1.9, false)
	if signal_observe != null:
		signal_observe.call("配药桌上的不锈钢治疗盘，自己滑下来摔在地上。")

func _fx_med_burst() -> void:
	horror_flicker(Vector3(-30.4, 3.2, 14.0), 1.5, true)
	horror.drop(Vector3(-30.9, 1.05, 14.7), "basin", "extra_clatter", 0.25)
	audio.at("extra_whisper", Vector3(-30.6, 1.4, 14.6), 0.6, 120)

func _after_progress(id: String) -> void:
	_refresh_gates()
	match id:
		"handover":
			_narrate("c0_handover")
			_queue_fx("c0_hall_hum", 4.0, _fx_hall_hum)
		"west":
			_narrate("c0_west_open")
			_queue_fx("anom_west", 2.0, _spawn_anomaly)
			_queue_fx("c0_west_static", 1.4, _fx_west_static)
		"register":
			_narrate("c0_register")
			_queue_fx("c0_rx_scrape", 1.8, _fx_rx_scrape)
		"rx":
			_narrate("c0_rx_open")
			_queue_fx("rx_drop", 1.5, _fx_rx_drop)
			_queue_fx("anom_rx", 2.6, _spawn_anomaly)
		"rx_order":
			_narrate("c0_rx_order")
			_queue_fx("anom_order", 2.0, _spawn_anomaly)
			_queue_fx("c0_rx_hum", 1.6, _fx_rx_hum)
		"med_solved":
			_narrate("c0_med_solved")
			_queue_fx("med_burst", 1.1, _fx_med_burst)
			_queue_fx("anom_med", 3.0, _spawn_anomaly)
			_queue_fx("c0_duty_lure", 4.6, _fx_duty_lure)
		"duty", "duty_east":
			_narrate("c0_duty_open")
			_queue_fx("c0_duty_figure", 2.0, _fx_duty_figure)
		"badge":
			_narrate("c0_badge")
			horror_flicker(Vector3(18.3, 3.2, 10.5), 2.0, false)
			_queue_fx("anom_badge", 2.0, _spawn_anomaly)
		"back_corridor":
			_narrate("c0_gate_open")
			_queue_fx("c0_gate_cue", 0.8, _fx_gate_cue)

# ---- 1.20 新增惊吓（lostwave CC0 音效）：让每个动线节点都有声音 + 异象 ----
func _scare_in_front(camera: Camera3D, delay: float, msg: String) -> void:
	if camera == null:
		return
	var fp := horror.open_spot(self, camera)
	scare_request = {"delay": delay, "pos": fp, "msg": msg}

func _fx_hall_hum() -> void:
	horror.hum(Vector3(-27.5, 1.5, -1.0), 0.3)
	audio.at("sc_drip", Vector3(_wx(2.0), 0.6, _wz(8.0)), 0.5, 200)
	if signal_observe != null:
		signal_observe.call("候诊区深处，好像有人在哼一首听不清词的歌。")

func _fx_west_static() -> void:
	var wp := Vector3(_wx(3.5), 1.2, _wz(0.65))
	audio.at("sc_static", wp, 0.5, 100)
	audio.at("sc_crt", wp, 0.4, 100)
	audio.at("sc_radio", wp, 0.38, 100)
	horror_flicker(Vector3(_wx(3.5), 3.2, _wz(0.65)), 1.8, false)
	if signal_observe != null:
		signal_observe.call("挂号处窗口后的旧显示器自己亮了，满屏雪花。")

func _fx_rx_scrape() -> void:
	var gp := Vector3(_wx(1.0), 1.2, _wz(11.9))
	audio.at("sc_scrape", gp, 0.68, 100)
	horror.whisper_at(gp + Vector3(0.4, 0.3, 0.3), 0.52)

func _fx_rx_hum() -> void:
	horror.hum(Vector3(_wx(1.0), 1.5, _wz(11.9)), 0.34)
	if signal_observe != null:
		signal_observe.call("药柜深处，飘来一段跑调的儿歌哼唱。")

func _fx_duty_lure() -> void:
	horror.slam(Vector3(_wx(18.3), 1.2, _wz(10.5)), 0.84)
	horror_flicker(Vector3(18.3, 3.2, 10.5), 2.0, false)
	audio.at("sc_numbers", Vector3(_wx(17.5), 1.5, _wz(10.2)), 0.36, 300)
	if signal_observe != null:
		signal_observe.call("值班室的方向，传来一声很重的关门声。")

func _fx_duty_figure() -> void:
	horror.apparition(Vector3(_wx(17.4), 0.0, _wz(10.4)), PI, 5.0)
	horror.stinger("3", 0.5)
	horror.whisper_at(Vector3(_wx(17.8), 1.5, _wz(10.3)), 0.5)
	if signal_observe != null:
		signal_observe.call("值班室的灯管闪了一下——窗边站过一个人。")

func _fx_gate_cue() -> void:
	var gp: Vector3 = doors["back_corridor"]["pos"]
	horror.slam(Vector3(gp.x, 1.2, gp.z), 0.86)
	horror.apparition(Vector3(gp.x, 0.0, gp.z + 1.3), 0.0, 5.0)
	horror.stinger("3", 0.55)


# 1.14：查房异常——按时把下一处“不对劲”摆出来（不弹提示、不出声，靠玩家自己发现）。
func _spawn_anomaly() -> void:
	if anomalies == null:
		return
	anomalies.activate_next()

func _report_anomaly(id: String) -> void:
	var info: Dictionary = anomalies.report(id)
	if info.is_empty():
		return
	archives += 1
	flags["anom_" + id] = true
	var p: Vector3 = info["pos"]
	audio.at("bell", p, 0.55, 900)
	horror_flicker(p + Vector3(0, 2.0, 0), 1.0, false)
	if signal_observe != null:
		signal_observe.call(str(info["note"]))

# 1.14：某处是否被顶灯照亮（供玩家紧张值判定）。灯灭/坏灯不算，半径随灯管功率放大。
func is_lit(pos: Vector3) -> bool:
	if not lights_on:
		return false
	for l in room_lamps:
		var watts: float = float(l.get_meta("watts", 0.0))
		if watts <= 0.0 or bool(l.get_meta("broken", false)):
			continue
		var r: float = 5.0 + watts * 3.5
		var dx: float = l.global_position.x - pos.x
		var dz: float = l.global_position.z - pos.z
		if dx * dx + dz * dz <= r * r:
			return true
	return false

func _find_item(id: String) -> Dictionary:
	for it in interactables:
		if str(it["id"]) == id and not bool(it.get("taken", false)):
			return {"pos": it["pos"]}
	return {}

# 当前主线目标点：HUD 方向距离与场景引导微光共用。
func guide_target() -> Dictionary:
	if not staged.is_empty():
		return {}
	if not collected.has("west_key"):
		return _find_item("west_key")
	if not doors["west"].open:
		return {"pos": doors["west"].pos}
	if not flags.has("register"):
		return _find_item("register")
	if not collected.has("rx_key"):
		return _find_item("rx_key")
	if not doors["rx"].open:
		return {"pos": doors["rx"].pos}
	if not flags.has("rx_order"):
		return _find_item("rx_order")
	if not collected.has("duty_key"):
		return _find_item("duty_key")
	if not doors["duty"].open and not doors["duty_east"].open:
		return {"pos": doors["duty"].pos}
	if not collected.has("badge"):
		return _find_item("badge")
	if not doors["back_corridor"].open:
		return {"pos": doors["back_corridor"].pos}
	return {}

func _update_guide(t: float) -> void:
	if _guide == null:
		return
	var g := guide_target()
	if g.is_empty() or not g.has("pos"):
		if _guide.visible:
			_guide.visible = false
		return
	var p: Vector3 = g["pos"]
	_guide.global_position = p + Vector3(0, 0.24, 0)
	_guide.visible = true
	_guide.light_energy = 0.16 + 0.08 * sin(t * 3.1)

func skip_intro() -> void:
	_intro_pending = false

func _tick_12(delta: float, camera: Camera3D) -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	if anomalies != null:
		anomalies.tick(delta)
	for i in range(_event_timers.size() - 1, -1, -1):
		var ev: Dictionary = _event_timers[i]
		ev.t -= delta
		if ev.t <= 0.0:
			_event_timers.remove_at(i)
			var fn: Callable = ev.fn
			if fn.is_valid():
				horror.run_cue(fn)
	for l in _lamp_fx.keys():
		var st: Dictionary = _lamp_fx[l]
		st.t -= delta
		if st.t <= 0.0:
			if int(st.mode) == 2:
				l.set_meta("broken", true)
				_power(l, 0.0)
			else:
				_power(l, 1.0)
			_lamp_fx.erase(l)
		else:
			_power(l, 1.0)
	for im in _indicator_mats.size():
		var mat: StandardMaterial3D = _indicator_mats[im]
		mat.emission_energy_multiplier = 1.22 + 0.26 * sin(t * 1.9 + float(im) * 0.9)
	for rec in _indicator_lights:
		var il: OmniLight3D = rec.light
		il.light_energy = float(rec.base) * (0.78 + 0.22 * sin(t * 2.1 + float(rec.phase)))
	if camera == null:
		return
	var ppos := camera.global_position
	ppos.y = 0.0
	horror.tick(delta, ppos, camera, self)
	if equipment.inside(ppos): return
	if _intro_pending:
		_intro_timer += delta
		if _intro_timer >= 1.8:
			_intro_pending = false
			_narrate("c0_intro")
	if not _fx_done.has("c0_watch1") and flags.has("handover"):
		if ppos.x > -31.0 and ppos.x < -13.5 and ppos.z > -8.2 and ppos.z < 3.6:
			_fx_done["c0_watch1"] = true
			horror.apparition(Vector3(-28.8, 0.0, -1.0), 0.0, 10.0)
			horror_flicker(Vector3(-27.0, 3.2, -3.0), 2.0, false)
			audio.at("extra_whisper", Vector3(-26.0, 1.5, -2.0), 0.6, 120)
			_narrate("c0_figure")
	if not _fx_done.has("c0_watch2") and collected.has("badge"):
		if ppos.z > 9.2 and ppos.z < 16.0 and ppos.x > -6.0 and ppos.x < 10.0:
			_fx_done["c0_watch2"] = true
			horror.apparition(Vector3(-1.6, 0.0, 15.9), PI, 11.0)
			horror_flicker(Vector3(-1.6, 3.2, 14.0), 2.2, false)
			_narrate("c0_figure2")
	# 1.20 新增：候诊区背后脚步 / 值班室贴脸 / 后廊铁门贴脸（各只触发一次）
	if _fx_done.has("c0_watch1") and not _fx_done.has("c0_behind1"):
		if ppos.x > -27.0 and ppos.x < -14.0 and ppos.z > -7.0 and ppos.z < 3.0:
			_fx_done["c0_behind1"] = true
			horror.behind(camera)
			horror_flicker(Vector3(-24.0, 3.2, -2.0), 1.8, false)
			if signal_observe != null:
				signal_observe.call("身后……有脚步跟了两步。")
	if collected.has("badge") and not _fx_done.has("c0_jump_duty"):
		if ppos.x > 20.5 and ppos.x < 29.0 and ppos.z > 6.0 and ppos.z < 14.0:
			_fx_done["c0_jump_duty"] = true
			horror.slam(Vector3(_wx(16.6), 1.2, _wz(10.5)), 0.82)
			_scare_in_front(camera, 0.16, "门在身后关上了。可你还没走到门口。")
	if collected.has("badge") and not _fx_done.has("c0_jump_gate"):
		var gd: Vector3 = doors["back_corridor"]["pos"]
		if Vector2(ppos.x - gd.x, ppos.z - gd.z).length() < 2.6:
			_fx_done["c0_jump_gate"] = true
			_scare_in_front(camera, 0.18, "铁门的小窗里，有一张脸正贴着玻璃看你。")
	_update_guide(t)

func _build_doors(room: Node3D) -> void:
	var specs := [
		{"id": "pharm_back", "c": 7, "r": 11, "axis": "v", "name": "药房后门", "need": "badge",
		 "locked": "门牌写着「药房后门 · 仅限夜班」。锁孔是老式铜锁，需要保安门禁卡。",
		 "open": "咔哒一声，药房后门开了。门后是通往医技楼的有顶连廊——但现在，先去大厅把该查的查完。"},
		{"id": "back_corridor", "c": 10, "r": 13, "axis": "h", "name": "后廊铁门", "need": "badge",
		 "locked": "铁门上贴着褪色封条：「往太平间翼 / 住院楼，凭保安卡」。门把手冰得刺骨。",
		 "open": "后廊铁门开了。走廊尽头挂着第二盏白灯笼，风从门缝里带出一股消毒水和香灰混在一起的味道。\n\n【序章完成】准备好后可前往下一章。", "clear": true}
	]
	for s in specs:
		var tex: Texture = G.sign_tex(s["name"], "", Color(0.86, 0.68, 0.38))
		var leaf: MeshInstance3D = B.door_frame(room, Vector3(_wx(float(s["c"])), 0, _wz(float(s["r"]))), CELL * 0.90, s["axis"], tex)
		B.label3d(leaf,str(s["name"]),Vector3(0,1.01,-0.081),PI,0.142,Color("f6e4bb"))
		doors[s["id"]] = {
			"id": s["id"], "cell": Vector2i(int(s["c"]), int(s["r"])), "axis": s["axis"],
			"name": s["name"], "need": s["need"], "locked": s["locked"],
			"open_text": s["open"], "clear": bool(s.get("clear", false)),
			"pos": Vector3(_wx(float(s["c"])), 1.2, _wz(float(s["r"]))),
			"open": false, "leaf": leaf, "leaf_rot": leaf.rotation.y
		}

func _build_items(room: Node3D) -> void:
	# 所有道具精确摆在桌面 / 柜台 / 托盘 / 抽屉上，不刷在地上
	var paper_tex: Texture = G.paper_tex()
	var paper_mat := B.m("paper", Color(1, 1, 1), 0.95, 0.04, paper_tex)
	var tal_tex: Texture = G.talisman_tex()
	var tal_mat := B.m("talisman", Color(1, 1, 1), 0.95, 0.0, tal_tex, Color(0.5, 0.2, 0.1), 0.2)
	var key_mat := B.m("key", Color(0.88, 0.68, 0.26), 0.35, 0.75, null, Color(0.8, 0.55, 0.15), 0.35)

	var specs := [
		{"id": "register", "c": 3.5, "r": 0.65, "y": 1.08, "kind": "doc", "mat": paper_mat, "scale": Vector3(0.34, 0.025, 0.44),
		 "title": "旧挂号簿 · 1993年7月14日",
		 "text": "最后一页被整齐撕去，只留下压痕。借着光能辨认出三个字：「周明远」。\n\n页边有一行护士用红笔写的备注：\n「03:00 后，别让任何人坐 307 的电梯。」\n\n你摸了摸口袋——你的工牌上，正是这个名字。\n\n值班须知：大厅取号、候诊区叫号、处置室销号。红灯亮着的机器还在等你。",
		 "hint": "翻看柜台上的旧挂号簿"},
		{"id": "prescription", "c": 3.6, "r": 10.8, "y": 0.84, "kind": "doc", "mat": paper_mat, "scale": Vector3(0.28, 0.02, 0.36),
		 "title": "配药单 · 编号 0300",
		 "text": "一张泛黄的配药单，病人姓名一栏被水浸糊了。\n\n药品栏写着：「朱砂三钱、铜钱七枚、长明灯油一盅」——根本不是给人吃的药。\n\n单据背面用铅笔写着：\n「药房后门的锁，保安有钥匙。」",
		 "hint": "查看药桌上的配药单"},
		{"id": "badge", "c": 18.3, "r": 10.5, "y": 0.84, "kind": "key", "mat": key_mat, "scale": Vector3(0.24, 0.03, 0.12),
		 "title": "保安门禁卡",
		 "text": "值班室桌上躺着一张门禁卡，卡片边缘磨损发白。\n\n卡背面贴着一张小纸条：\n「药房后门 / 后廊门 / 配电室通用。别弄丢，夜班只有这一张。」\n\n【获得：保安门禁卡】可开启药房后门与后廊铁门。",
		 "hint": "拿取桌上的保安门禁卡"},
		{"id": "elevator", "c": 11.98, "r": 9.54, "y": 1.45, "kind": "doc", "mat": tal_mat, "scale": Vector3(0.14, 0.30, 0.02),
		 "title": "电梯面板",
		 "text": "老式按钮面板，1F、2F、3F 的漆都磨掉了。\n\n但最上面亮着一盏暗红的「4F」，最下面亮着「B1」——这栋楼只有三层。\n\n数字「03:00」在显示屏上反复跳动，电梯门缝里，隐隐飘出一线白灯笼的光。",
		 "hint": "按下电梯的 4F 键"},
		{"id": "mirror", "c": 14.48, "r": 7.0, "y": 1.25, "kind": "doc", "mat": tal_mat, "scale": Vector3(0.14, 0.30, 0.02),
		 "title": "红布蒙镜",
		 "text": "大厅整面镜子被红布盖住，布角微微掀开。\n\n你伸手想掀，布下传来指甲刮玻璃的声音……\n\n布料自己缓缓合拢，贴得严严实实。",
		 "hint": "掀开红布", "once": true, "scare": "镜子里，多站了一个人。"},
		{"id": "torn_page", "c": 14.48, "r": 7.4, "y": 1.02, "kind": "key", "mat": paper_mat, "scale": Vector3(0.26, 0.02, 0.34),
		 "title": "被撕下的挂号页",
		 "text": "红布下方的镜框缝隙里，卡着被撕掉的那页纸。\n\n上面只有一行名单：\n「夜班值班：周明远、林素、陈建国、赵德海」\n\n四个人。而登记日期是——今天。\n\n【获得：撕页名单】",
		 "hint": "取出镜框里的纸", "requires": "mirror"},
		{"id": "paperdoll", "c": 4.3, "r": 8.3, "y": 0.92, "kind": "doc", "mat": tal_mat, "scale": Vector3(0.14, 0.30, 0.02),
		 "title": "纸扎童女",
		 "text": "候诊区一排纸扎童男童女，面朝走廊。\n\n你数了一遍：七个童男，七个童女。\n\n转过身再数——八个童女。多出来的那个，眼睛是画上去的，却正对着你。\n\n【旧物档案 1/24：纸扎铺送货单】",
		 "hint": "端详多出来的纸扎童女", "once": true, "scare": "多出来的那个童女，转过了头。", "archive": true},
		{"id": "window", "c": 17.5, "r": 0.65, "y": 1.08, "kind": "doc", "mat": tal_mat, "scale": Vector3(0.14, 0.30, 0.02),
		 "title": "收费窗口",
		 "text": "窗口后的灯忽然亮了。\n\n玻璃后面坐着个人，穿着九十年代的蓝白护士服，低头写着什么。\n\n你靠近一步，她抬起头——\n\n椅子是空的。",
		 "hint": "轻敲收费窗口的玻璃", "once": true},
		{"id": "stretcher", "c": 11.5, "r": 14.0, "y": 0.78, "kind": "doc", "mat": tal_mat, "scale": Vector3(0.16, 0.28, 0.02),
		 "title": "急诊通道",
		 "text": "空担架车横在通道中央，轮子却不紧不慢地自己往前滚了半米。\n\n车兜上留着一圈暗褐色的印子，像有人刚躺过。",
		 "hint": "查看担架车", "once": true, "scare": "担架上的压痕，还是温的。"},
		{"id": "hook", "c": 18.5, "r": 6.1, "y": 0.84, "kind": "doc", "mat": paper_mat, "scale": Vector3(0.28, 0.02, 0.34),
		 "title": "处置室",
		 "text": "托盘里放着一把生锈的缝合钩，旁边压着半张「拆迁前勘察记录」。\n\n记录上画着旧义庄的位置，正压在门诊楼与旧楼 B 栋之间。\n\n【旧物档案 2/24：拆迁前勘察记录】",
		 "hint": "翻看处置室托盘", "archive": true, "scare": "托盘里的缝合钩，勾住了你的袖口。"}
	]
	for s in specs:
		var holder := Node3D.new()
		holder.position = Vector3(_wx(float(s["c"])), float(s["y"]), _wz(float(s["r"])))
		match s["id"]:
			"stretcher":
				holder.position.z=stretcher_node.position.z
				holder.rotation.y=PI/2
			"register": holder.position=Vector3(-22.4,H_COUNTER,-22.035)
			"window": holder.position=Vector3(22.4,1.45,-22.25)
			"badge","prescription": holder.position.y=H_DESK
			"hook": holder.position.y=H_DESK+0.035
			"mirror":
				holder.position.x=12.61
				holder.rotation.y=-PI/2
			"torn_page":
				holder.position.x=12.606
				holder.rotation.z=PI/2
			"elevator": holder.position=Vector3(4.775,1.58,6.693)
		s["y"]=holder.position.y
		_item_carrier(holder, str(s["id"]), s["mat"], s["scale"])
		room.add_child(holder)
		var entry := {
			"id": s["id"], "pos": holder.position, "title": s["title"], "text": s["text"],
			"hint": s["hint"], "kind": s["kind"], "requires": s.get("requires", ""),
			"once": bool(s.get("once", false)), "scare_msg": s.get("scare", ""),
			"archive": bool(s.get("archive", false)), "taken": false, "node": holder,
			"base_y": float(s["y"])
		}
		interactables.append(entry)

# 1.32 P2：房主种子下发的两条动态交叉线索（挂号底联 / 药袋编号）。
# 不参与 chapter_goal 主线链，也不改 UNLOCK、calls、gate 与既有坐标。
func apply_case(case: Dictionary) -> void:
	var prev: Dictionary = {}
	for it in interactables:
		var cid: String = str(it.get("id", ""))
		if cid.begins_with("case_"):
			prev[cid] = bool(it.get("taken", false))
			var old: Node3D = it.get("node", null)
			if old != null: old.queue_free()
	var keep: Array = []
	for it in interactables:
		if not str(it.get("id", "")).begins_with("case_"): keep.append(it)
	interactables = keep
	var clues: Array = case.get("clues", [])
	var spots: Array = [Vector3(-21.65, H_COUNTER + 0.02, -22.035),
		Vector3(_wx(4.35), H_DESK + 0.02, _wz(10.8))]
	for i in range(mini(2, clues.size())):
		var c: Dictionary = clues[i]
		var holder := Node3D.new()
		holder.position = spots[i]
		var chart := B.m("case_page", Color(1, 1, 1), 0.95, 0.04, G.paper_tex())
		B.box(holder, Vector3(0.27, 0.008, 0.34), Vector3.ZERO, chart)
		add_child(holder)
		var taken: bool = bool(prev.get(str(c.id), false))
		holder.visible = not taken
		interactables.append({
			"id": str(c.id), "pos": holder.position, "title": str(c.title), "text": str(c.text),
			"hint": str(c.hint), "kind": "doc", "requires": "", "once": false,
			"scare_msg": "", "archive": false, "taken": taken, "node": holder,
			"base_y": holder.position.y
		})

func _item_carrier(g: Node3D, id: String, mat: Material, scale: Vector3) -> void:
	# 所有交互物均为真实载体，彻底去掉发光小方块与常驻提示点光
	var chart := B.m("chart_page", Color(1, 1, 1), 0.96, 0.02, G.chart_tex())
	var cover := B.m("ledger_cover", Color(0.24, 0.14, 0.10), 0.85)
	var plastic := B.m("badge_card", Color(0.59, 0.64, 0.61), 0.45, 0.02)
	var photo := B.m("badge_photo", Color(0.18, 0.28, 0.36), 0.5)
	var rust := B.m("rust_hook", Color(0.32, 0.22, 0.16), 0.85, 0.55)
	var ink := B.m("ink_black", Color(0.04, 0.04, 0.04), 0.9)
	match id:
		"register":
			# 老式硬壳挂号簿：封面 + 纸页 + 书脊 + 红印章
			B.box(g, Vector3(0.36, 0.016, 0.46), Vector3(0, 0.008, 0), cover)
			B.box(g, Vector3(0.33, 0.024, 0.43), Vector3(0.006, 0.012, 0), chart)
			B.box(g, Vector3(0.03, 0.022, 0.46), Vector3(-0.168, 0.011, 0), cover)
			B.box(g, Vector3(0.14, 0.003, 0.05), Vector3(0.06, 0.025, 0.14),
				B.m("red_stamp", Color(0.62, 0.12, 0.09), 0.9))
		"prescription", "torn_page", "hook":
			# 泛黄病历纸 / 配药单 / 勘察记录
			B.box(g, Vector3(scale.x, 0.006, scale.z), Vector3(0, 0.003, 0), chart, Vector3(0, 0.08, 0))
			if id == "hook":
				B.cyl(g, 0.006, 0.20, Vector3(0.10, 0.014, -0.06), rust, 6, Vector3(0, 0.4, PI / 2))
				B.cyl(g, 0.006, 0.08, Vector3(0.19, 0.014, -0.10), rust, 6, Vector3(0, 0.4, 0))
		"badge":
			# 保安门禁卡：塑料卡 + 照片 + 挂绳
			B.box(g, Vector3(0.15, 0.006, 0.10), Vector3(0, 0.003, 0), plastic)
			B.box(g, Vector3(0.04, 0.007, 0.05), Vector3(-0.04, 0.004, 0), photo)
			B.box(g, Vector3(0.08, 0.007, 0.012), Vector3(0.03, 0.004, 0.02), ink)
			B.box(g, Vector3(0.008, 0.004, 0.14), Vector3(0.065, 0.003, -0.11),
				B.m("lanyard", Color(0.16, 0.22, 0.34), 0.95))
		"elevator":pass # 直接锚定实体按钮，无悬空方块。
		"window":
			B.box(g,Vector3(0.11,0.276,0.006),Vector3(0.577,0,0),mat,Vector3(0,0,-0.069))
		"mirror", "paperdoll":
			# 红布 / 童女 / 收费窗口上的朱砂符（顶端与交互点齐平，便于落点审计）
			B.box(g, Vector3(scale.x, scale.y, 0.006),
				Vector3(0, -scale.y * 0.5 if id == "paperdoll" else 0.0, 0), mat)
		"stretcher":
			# 担架车上的病历卡 + 压痕
			B.box(g, Vector3(0.20, 0.005, 0.26), Vector3(0, 0.002, 0), chart)
			B.box(g, Vector3(0.09, 0.002, 0.11), Vector3(0.14, 0.005, 0.10),
				B.m("stain", Color(0.22, 0.05, 0.04), 0.98))
		_:
			B.box(g, scale, Vector3.ZERO, mat)

func _build_scare_entity(room: Node3D) -> void:
	scare_entity = B.scare_figure(room, Vector3.ZERO)
	scare_entity.visible = false
	B.light(scare_entity, Vector3(0,1.6,0.5), Color("96c9c7"), 0.46, 2.2)

func _trigger_scare(pos: Vector3, msg: String) -> void:
	if signal_scare != null: signal_scare.call(msg, pos)

func show_scare(pos: Vector3, yaw: float) -> void:
	scare_entity.position = pos
	scare_entity.rotation.y = yaw
	scare_entity.visible = true
	scare_timer = 5.0
	horror.shock_seen = 0.0
	audio.at("impact", pos + Vector3.UP * 1.33, 0.83, 1400)

# 取景和执行只走同一个准星解析器；距离相近时优先靠近视线的物品。
func _clear_path(eye:Vector3,target:Vector3,kind:String)->bool:
	if equipment.inside(eye) or equipment.inside(target): return equipment.inside(eye) and equipment.inside(target)
	var distance:=eye.distance_to(target)
	var count:=ceili(distance/0.075)
	for i in range(1,count):
		var point:=eye.lerp(target,float(i)/count)
		var cell:=cell_of(point.x,point.z)
		if cell.x<0 or cell.y<0 or cell.x>=COLS or cell.y>=ROWS or GRID[cell.y][cell.x]=="#":return false
		if kind!="door":
			for gate in doors.values():
				if gate.open or gate.cell!=cell:continue
				if absf((point.x-gate.pos.x) if gate.axis=="v" else (point.z-gate.pos.z))<0.095:return false
	for box:AABB in occluders:
		if box.grow(0.052).has_point(target) or box.has_point(eye):continue
		if box.intersects_segment(eye,target)!=null:return false
	return true

func _focus(pos:Vector3,look:Vector3,eye_height:float)->Dictionary:
	if not staged.is_empty():return {}
	var eye:=pos+Vector3.UP*eye_height
	var direction:=look.normalized()
	var flat:=Vector2(look.x,look.z).normalized()
	var best:Dictionary={}
	var score:=INF
	for kind in ["item","switch","door"]:
		var targets:Array=interactables if kind=="item" else (switches if kind=="switch" else doors.values())
		for ref in targets:
			if kind=="item":
				if ref.taken or (ref.requires!="" and not flags.has(ref.requires)) or (ref.once and flags.has(ref.id)) or not _unlocked(ref):continue
				if ref.has("puzzle_id") and ref.node!=null and not ref.node.visible:continue
			elif kind=="door" and (ref.open or ref.get("opening",false)):continue
			var offset:Vector3=ref.pos-eye
			var horizontal:=Vector2(offset.x,offset.z)
			var distance:=horizontal.length()
			if distance>=(2.0 if kind=="switch" else (2.6 if kind=="door" else 2.4)):continue
			# 钥匙类小物件：藏在一堆台面陈设里很难瞄，放宽夹角/俯仰阈值并加权优先。
			var is_key:bool=kind=="item" and String(ref.get("kind",""))=="key"
			var alignment:=horizontal.normalized().dot(flat)
			if alignment<(0.42 if is_key else 0.57) and (distance>0.42 or direction.y> -0.56):continue
			var d:=offset.normalized().dot(direction)
			if d<(0.05 if is_key else 0.18):continue
			var rank:float=distance*0.14+(1.0-alignment)*0.6+(1.0-d)
			if is_key:rank-=0.55
			if rank>=score or not _clear_path(eye,ref.pos,kind):continue
			var hint:String
			match kind:
				"item":hint=ref.hint
				"switch":hint="开关：" + ("关灯" if lights_on else "开灯")
				"door":
					if collected.has(ref.need):hint="解锁  ·  "+ref.name
					elif access.KEYS.has(ref.need):hint="已锁  ·  需要"+access.KEYS[ref.need][0]+"钥匙"
					else:hint="已锁  ·  需要保安门禁卡"
			score=rank
			best={"type":kind,"ref":ref,"hint":hint}
	return best

# 分区名称：与主界面左上角区域标签对应，HUD 通过 region_of 取中文名。
func region_of(c:Vector2i)->String:
	if c.x >= COLS: return "密档室"
	var room:="门诊大厅"
	if c.y<=3:
		if c.x<=7:room="挂号处"
		elif c.x>=14:room="收费处"
		else:room="正门"
	elif c.y<=8:
		if c.x<=5:room="候诊区"
		elif c.x>=16:room="处置室"
	elif c.y<=12:
		if c.x<=7:room="药房"
		elif c.x>=15:room="值班室"
		else:room="电梯厅"
	else:room="急诊通道"
	return room

func get_prompt(pos:Vector3,look:Vector3,eye_height:=1.66)->String:
	var best:=_focus(pos,look,eye_height)
	if best.is_empty():
		var a:Dictionary=anomalies.check(pos,look,eye_height)
		if not a.is_empty():
			aim_point=a["pos"]
			return str(a["hint"])
		return ""
	aim_point=best.ref.pos
	return best.hint

func interact(player_pos:Vector3,look_dir:Vector3,eye_height:=1.66)->void:
	var best:=_focus(player_pos,look_dir,eye_height)
	if best.is_empty():
		var a:Dictionary=anomalies.check(player_pos,look_dir,eye_height)
		if not a.is_empty():
			_report_anomaly(str(a["id"]))
		return
	if best.type=="switch":
		lights_on=not lights_on
		for l in room_lamps:_power(l,1.0)
		for sw in switches:sw.node.get_meta("rocker").rotation.x=0.27 if lights_on else -0.27
		audio.at("relay",best.ref.pos,0.68)
		if signal_prompt!=null:signal_prompt.call("开关：关灯" if lights_on else "开关：开灯")
		return
	var fd:=Vector3(look_dir.x,0,look_dir.z).normalized()
	if best["type"] == "item":
		var it = best["ref"]
		if it.has("puzzle_id"):
			_puzzle_act(it, player_pos, fd)
			return
		if it.kind == "unit": return
		if it.kind == "call":
			calls.press(it.call_index, flags)
			return
		if it.has("observe"):
			flags[it["id"]] = true
			audio.at("paper",it.pos,0.78)
			if signal_observe != null:
				signal_observe.call(String(it["observe"]))
			return
		if it["id"].begins_with("med_"):
			_med_drawer(it)
			return
		if it["id"]=="sealed":
			var has_left:=flags.has("account_key")
			var has_right:=flags.has("bed_key")
			if not has_left or not has_right:
				audio.at("lock",it.pos,0.84,550)
				if signal_prompt!=null:
					signal_prompt.call("封存抽屉还缺钥匙")
				if signal_doc!=null:
					var note:="需要收费处复核台和处置室 01 床的两把钥匙。"
					if has_left:note="左锁已开，右锁钥匙在处置室 01 床的床头柜。"
					if has_right:note="右锁已开，左锁钥匙在收费处的票据复核台。"
					signal_doc.call("双锁 · 封存病案",note)
				return
			rounds.unlock()
			audio.at("drawer",it.pos)
		flags[it["id"]] = true
		if it.id in ["window","night_line","elevator"]:
			staged=it
			if it.id=="window":shift.knock(audio)
			elif it.id=="elevator":shift.call_lift(audio)
			else:shift.answer(audio)
		elif it["id"]=="call_bell":
			rounds.call_next(true)
			audio.at("bell",it.pos,1.0,750)
		elif it["kind"] == "key":
			collected.append(it["id"])
			audio.at("key",it.pos)
		elif it.id!="sealed":
			audio.at("paper",it.pos,0.93)
		if it["archive"]:
			archives += 1
		journal.append({"title": it["title"], "text": it["text"]})
		if it["node"] != null:
			it["node"].visible = false
			it["taken"] = true
		if not staged.is_empty():return
		if it["id"] == "paperdoll":
			for d in dolls:
				if d.has_meta("is_extra"):
					d.set_meta("turned", true)
		if it["scare_msg"] != "":
			var p:Vector3=it["pos"]
			p.y=0
			# 从交互者身边选空地，防止惊吓人物直接嵌入镜框或担架。
			for offset in [0.0,1.1,-1.1,2.2,-2.2,PI]:
				var candidate:=player_pos+fd.rotated(Vector3.UP,offset)*1.52
				candidate.y=0
				if not is_blocked(candidate.x,candidate.z) and not is_blocked(candidate.x-0.26,candidate.z) and not is_blocked(candidate.x+0.26,candidate.z) and not is_blocked(candidate.x,candidate.z-0.26) and not is_blocked(candidate.x,candidate.z+0.26):
					p=candidate
					break
			scare_request={"delay":0.32,"pos":p,"msg":it.scare_msg}
		if signal_doc != null:
			signal_doc.call(it["title"], it["text"])
		_after_progress(str(it["id"]))
	else:
		var d = best["ref"]
		if d["need"] != "" and not collected.has(d["need"]):
			audio.at("lock",d.pos,0.84,550)
			if signal_doc != null:
				signal_doc.call(d["name"] + " · 锁着", d["locked"])
			return
		if d.has("opening"):
			d.opening=true
			audio.at("key",d.pos,0.83)
			audio.at("door",d.pos,0.87)
			if signal_prompt!=null:signal_prompt.call("")
			return
		d["open"] = true
		if d.get("leaf",null)!=null:
			var leaf:MeshInstance3D=d["leaf"]
			var base_y:float=float(d.get("leaf_rot",leaf.rotation.y))
			leaf.visible=true
			leaf.rotation.y=base_y
			var old=leaf.get_meta("swing") if leaf.has_meta("swing") else null
			if old!=null and old.is_valid():old.kill()
			var tw:=leaf.create_tween()
			tw.tween_property(leaf,"rotation:y",base_y+(1.2 if d["axis"]=="h" else -1.2),0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			leaf.set_meta("swing",tw)
		audio.at("door",d.pos,1.0,600)
		if signal_doc != null:
			signal_doc.call(d["name"] + " · 已开启", d["open_text"])
		_after_progress(str(d["id"]))
		if d["id"]=="back_corridor" and signal_scare!=null:
			signal_scare.call("门后没有人。可你听见身后有人在呼吸。")
		if d["clear"] and signal_clear != null:
			signal_clear.call()

# 1.35 逐房间交互谜题：线索牌与选项牌摆在各房间空位，进度写 flags 随快照同步。
func _build_room_puzzles(room: Node3D) -> void:
	var clue_mat := B.m("rp_clue", Color("e3d3b0"), 0.92, 0.02, G.paper_tex())
	var opt_mat := B.m("rp_opt", Color("c9b48c"), 0.86, 0.08, G.chart_tex())
	for spec in puzzles.for_chapter(1):
		var pid: String = str(spec["id"])
		var cl: Dictionary = spec["clue"]
		var cp := Vector3(_wx(float(spec["c"]) + float(cl["dc"])), float(cl["y"]), _wz(float(spec["r"]) + float(cl["dr"])))
		var clue_node := Node3D.new()
		clue_node.position = cp
		B.box(clue_node, Vector3(0.18, 0.035, 0.22), Vector3.ZERO, clue_mat)
		room.add_child(clue_node)
		interactables.append({
			"id": pid + "_clue", "pos": cp, "title": str(spec["clue_title"]), "text": str(spec["clue_text"]),
			"hint": str(spec["clue_hint"]), "kind": "puzzle", "requires": "", "once": false,
			"scare_msg": "", "archive": false, "taken": false, "node": clue_node, "base_y": cp.y,
			"puzzle_id": pid, "choice": "clue"
		})
		for opt in spec["options"]:
			var op := Vector3(_wx(float(spec["c"]) + float(opt["dc"])), float(opt["y"]), _wz(float(spec["r"]) + float(opt["dr"])))
			var tile := Node3D.new()
			tile.position = op
			B.box(tile, Vector3(0.16, 0.06, 0.20), Vector3.ZERO, opt_mat)
			room.add_child(tile)
			interactables.append({
				"id": pid + "_" + str(opt["id"]), "pos": op, "title": str(spec["prop"]), "text": "",
				"hint": str(spec["hint"]) + " · " + str(opt["label"]), "kind": "puzzle",
				"requires": "", "once": false, "scare_msg": "", "archive": false,
				"taken": false, "node": tile, "base_y": op.y,
				"puzzle_id": pid, "choice": str(opt["id"])
			})

func _sync_puzzle_visuals() -> void:
	for it in interactables:
		var pid: String = str(it.get("puzzle_id", ""))
		if pid == "": continue
		var choice: String = str(it.get("choice", ""))
		var node: Node3D = it.get("node", null)
		if node == null: continue
		var show := true
		if choice == "clue":
			show = not puzzles.has_clue(flags, pid)
		elif puzzles.is_solved(flags, pid):
			show = false
		else:
			var d: Dictionary = puzzles.def(pid)
			var step: int = puzzles.step_of(flags, pid)
			var idx: int = -1
			for i in range(int(d["solution"].size())):
				if str(d["solution"][i]) == choice: idx = i; break
			show = idx < 0 or idx >= step
		node.visible = show

func _puzzle_act(it: Dictionary, player_pos: Vector3, fd: Vector3) -> void:
	var pid: String = str(it["puzzle_id"])
	var res: Dictionary = puzzles.act(pid, str(it["choice"]), flags, journal)
	archives += int(res.get("archives_delta", 0))
	_sync_puzzle_visuals()
	var sound: String = str(res.get("sound", "paper"))
	audio.at(sound, it["pos"], 0.84 if sound == "lock" else 0.80, 550 if sound == "lock" else 0)
	if res["status"] == "clue" or res["status"] == "solved":
		if signal_doc != null: signal_doc.call(str(res["title"]), str(res["text"]))
	if res["status"] == "solved":
		_after_progress(pid)
	var scare: String = str(res.get("scare", ""))
	if scare != "":
		var p: Vector3 = it["pos"]
		p.y = 0
		for offset in [0.0, 1.1, -1.1, 2.2, -2.2, PI]:
			var candidate := player_pos + fd.rotated(Vector3.UP, offset) * 1.52
			candidate.y = 0
			if not is_blocked(candidate.x, candidate.z) and not is_blocked(candidate.x-0.26,candidate.z) and not is_blocked(candidate.x+0.26,candidate.z) and not is_blocked(candidate.x,candidate.z-0.26) and not is_blocked(candidate.x,candidate.z+0.26):
				p = candidate
				break
		scare_request = {"delay": 0.32, "pos": p, "msg": scare}
	if signal_prompt != null: signal_prompt.call(str(res["hint"]))

# 药房组合谜题：按配药单药名顺序（茯苓→柴胡→甘草→半夏）拉屉，
# 对应编号 12→03→19→07；顺序不对或重复拉同一只，四只全部推回重来。
func _med_drawer(it: Dictionary) -> void:
	var seq: Array = rounds.med_seq
	if rounds.med_solved:
		audio.at("drawer", it["pos"], 0.66, 800)
		if signal_prompt != null:
			signal_prompt.call("药屉已经全部拉开")
		return
	var step: int = rounds.med_step
	if step < seq.size() and it["id"] == seq[step]:
		rounds.med_pull(it["id"], true)
		rounds.med_step = step + 1
		audio.at("drawer", it["pos"], 0.9)
		if signal_prompt != null:
			signal_prompt.call("药屉 %s 已拉开（%d / %d）" % [str(it["id"]).substr(4), int(rounds.med_step), seq.size()])
		if rounds.med_step >= seq.size():
			rounds.med_solved = true
			flags["med_solved"] = true
			archives += 1
			audio.at("key", it["pos"], 0.86)
			journal.append({"title": "药房 · 配药完成", "text": "四只药屉按方子上的顺序拉开了。最底层压着一张领药单：1993 年 7 月 15 日，地西泮 10 支，领药人周明远。签收栏空着。\n\n【支线完成：第七个夜班】"})
			if signal_doc != null:
				signal_doc.call("药房 · 配药完成", "四只药屉按方子上的顺序拉开了。最底层压着一张领药单：1993 年 7 月 15 日，地西泮 10 支，领药人周明远。签收栏空着。\n\n【支线完成：第七个夜班】")
			_after_progress("med_solved")
		return
	for id in seq:
		rounds.med_pull(id, false)
	rounds.med_step = 0
	audio.at("lock", it["pos"], 0.84, 550)
	if signal_prompt != null:
		signal_prompt.call("顺序不对，药屉全都推了回去")

func export_state()->Dictionary:
	var doors_open:Dictionary={}
	for id in doors:
		var d=doors[id]
		doors_open[id]={"open":bool(d.get("open",false)),"elapsed":float(d.get("elapsed",0.0))}
	var taken:Array=[]
	for it in interactables:
		if bool(it.get("taken",false)):taken.append(str(it["id"]))
	var fl:Dictionary={}
	for k in flags:fl[str(k)]=bool(flags[k])
	return {
		"flags":fl,
		"collected":collected.duplicate(),
		"journal":journal.duplicate(true),
		"archives":archives,
		"doors":doors_open,
		"taken":taken,
		"lights_on":lights_on,
		"med_step":rounds.med_step,
		"med_solved":rounds.med_solved,
		"fx_done":_fx_done.keys(),
		"anomalies":anomalies.export_state()
	}

func import_state(d:Dictionary)->void:
	reset_game()
	flags.clear()
	var fl=d.get("flags",{})
	if fl is Dictionary:
		for k in fl:flags[str(k)]=bool(fl[k])
	collected.clear()
	var col=d.get("collected",[])
	if col is Array:
		for v in col:collected.append(str(v))
	journal.clear()
	var jr=d.get("journal",[])
	if jr is Array:
		for e in jr:
			if e is Dictionary:journal.append({"title":str(e.get("title","")),"text":str(e.get("text",""))})
	archives=int(d.get("archives",0))
	lights_on=bool(d.get("lights_on",true))
	var dd=d.get("doors",{})
	if dd is Dictionary:
		for id in doors:
			var rec=dd.get(id,{})
			var op:=false
			var el:=0.0
			if rec is Dictionary:
				op=bool(rec.get("open",false))
				el=float(rec.get("elapsed",0.0))
			elif rec is bool:
				op=bool(rec)
				el=1.0 if op else 0.0
			doors[id]["open"]=op
			# 1.29 P0-01：只重置本来就是「闸门」的门。_build_doors 的普通门没有 opening 键，
			# 误加会让 interact 走 access.tick 的开启动画分支，而它们不在 gates 里 → 续玩后永远开不了门。
			if doors[id].has("opening"): doors[id]["opening"]=false
			if doors[id].has("elapsed"):doors[id]["elapsed"]=el
			if doors[id].get("leaf",null)!=null:
				var lf:MeshInstance3D=doors[id]["leaf"]
				var old=lf.get_meta("swing") if lf.has_meta("swing") else null
				if old!=null and old.is_valid():old.kill()
				lf.visible=not op
				lf.rotation.y=float(doors[id].get("leaf_rot",lf.rotation.y))
	for g in access.gates:
		if bool(g.get("open",false)):access.pose(g,1.0)
		else:access.pose(g,0.0)
	var tk=d.get("taken",[])
	if tk is Array:
		for it in interactables:
			var t:bool=tk.has(str(it["id"]))
			it["taken"]=t
			if it["node"]!=null:it["node"].visible=not t
	_fx_done.clear()
	var fxd=d.get("fx_done",[])
	if fxd is Array:
		for v in fxd:_fx_done[str(v)]=true
	if anomalies != null:
		anomalies.import_state(d.get("anomalies", {}))
	_intro_pending=false
	rounds.med_step=clampi(int(d.get("med_step",0)),0,rounds.med_seq.size())
	rounds.med_solved=bool(d.get("med_solved",false))
	for i in rounds.med_seq.size():
		var id:String=rounds.med_seq[i]
		var front=rounds.med_drawers.get(id,null)
		if front==null:continue
		var tw=front.get_meta("med_tw") if front.has_meta("med_tw") else null
		if tw!=null and tw.is_valid():tw.kill()
		front.position.z=0.21 if (rounds.med_solved or i<rounds.med_step) else 0.0
	if flags.has("sealed") and rounds.drawer!=null:
		rounds.drawer.position.z=0.31
	_reset_lamp_fx()
	for sw in switches:
		if sw.get("node",null)!=null:
			var rocker=sw.node.get_meta("rocker") if sw.node.has_meta("rocker") else null
			if rocker!=null:rocker.rotation.x=0.27 if lights_on else -0.27
	if scare_entity!=null:scare_entity.visible=false
	scare_request={}
	scare_timer=0.0
	_sync_puzzle_visuals()
	_refresh_gates()

func reset_game() -> void:
	access.reset()
	shift.reset()
	staged={}
	scare_request={}
	audio.stop_actions()
	for sw in switches:sw.node.get_meta("rocker").rotation.x=0.27
	rounds.reset()
	rounds.call_next(false)
	flags.clear(); collected.clear(); journal.clear(); archives = 0
	lights_on = true
	for it in interactables:
		it["taken"] = false
		if it["node"] != null:
			it["node"].visible = true
	for d in doors.values():
		d["open"] = false
		if d.has("opening"):d["opening"]=false
		if d.has("leaf") and d["leaf"]!=null:
			var lf:MeshInstance3D=d["leaf"]
			var old=lf.get_meta("swing") if lf.has_meta("swing") else null
			if old!=null and old.is_valid():old.kill()
			lf.visible=true
			lf.rotation.y=float(d.get("leaf_rot",lf.rotation.y))
	for doll in dolls:
		if doll.has_meta("is_extra"):
			doll.set_meta("turned", false)
			doll.rotation.y = PI
	_reset_lamp_fx()
	if scare_entity != null:
		scare_entity.visible = false
	scare_timer = 0.0
	_fx_done.clear()
	_event_timers.clear()
	_intro_pending = true
	_intro_timer = 0.0
	if horror != null:
		horror.clear()
	if anomalies != null:
		anomalies.reset()
	if _guide != null:
		_guide.visible = false
	_sync_puzzle_visuals()
	_refresh_gates()

func _process(delta: float) -> void:
	access.tick(delta)
	var camera:=get_viewport().get_camera_3d()
	_tick_12(delta, camera)
	if camera:
		var finished:=shift.tick(delta,camera.global_position,audio)
		if not staged.is_empty() and finished:
			var it:=staged
			staged={}
			if it.id=="window" and signal_scare!=null:
				signal_scare.call("她抬起头——脸已经贴在玻璃内侧。")
			if signal_doc!=null:signal_doc.call(it.title,it.text)
	if not scare_request.is_empty():
		scare_request.delay-=delta
		if scare_request.delay<=0:
			_trigger_scare(scare_request.pos,scare_request.msg)
			scare_request={}
	var t := float(Time.get_ticks_msec()) * 0.001
	for i in lanterns.size():
		lanterns[i].rotation.z = sin(t * 1.2 + float(i) * 2.0) * 0.055
	# 纸扎童男童女：无骨骼资产下的程序化微动，静止时也有"纸在动"的错觉。
	for i in dolls.size():
		var d:Node3D=dolls[i]
		d.rotation.z=sin(t*0.85+float(i)*1.7)*0.018
		if d.has_meta("is_extra"):
			if bool(d.get_meta("turned",false)):
				d.rotation.y=lerp_angle(d.rotation.y,sin(t*1.1)*0.05,clampf(delta*16.0,0.0,1.0))
			else:
				d.rotation.y=lerp_angle(d.rotation.y,float(d.get_meta("base_rot_y",0.0))+sin(t*0.62)*0.085,clampf(delta*10.0,0.0,1.0))
	if scare_entity != null and scare_entity.visible:
		scare_entity.rotation.z=sin(t*23.0)*0.028
	if lights_on:
		for l in flicker_lamps:
			var phase:=fposmod(t+l.position.x*0.53,17.0)
			_power(l,0.13 if phase<0.23 else 0.98+0.02*sin(t*1.3))
	if stretcher_node != null:
		var target_x:=_wx(11.5)+sin(t*0.45)*0.30
		var eye:=get_viewport().get_camera_3d()
		if eye==null or absf(eye.global_position.z-stretcher_node.position.z)>0.77 or absf(eye.global_position.x-target_x)>1.39:
			stretcher_node.position.x=move_toward(stretcher_node.position.x,target_x,delta*0.18)
		for it in interactables:
			if it["id"]=="stretcher":
				it["node"].position.x=stretcher_node.position.x
				it["pos"]=it["node"].position
	if scare_timer > 0.0:
		scare_timer -= horror.shock_step(delta, camera, self, scare_entity)
		if scare_timer <= 0.0 and scare_entity != null:
			scare_entity.visible = false
