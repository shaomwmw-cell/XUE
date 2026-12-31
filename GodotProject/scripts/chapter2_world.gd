extends Node3D
class_name Chapter2World

# 第一章 · 住院楼三层：独立关卡世界。
# 与序章（chapter1_world.gd）对上层暴露同一套接口：setup / get_prompt / interact /
# is_blocked / step_height / cell_of / doors / interactables / reset_game / region_of，
# 因此 main.gd、player.gd、HUD 不需要区分章节。

const B = preload("res://scripts/builder.gd")
const G = preload("res://scripts/texture_gen.gd")
const P = preload("res://scripts/pbr.gd")
const Models = preload("res://scripts/models.gd")
const AudioGen = preload("res://scripts/audio_gen.gd")
const Art = preload("res://scripts/ward_art.gd")

const CELL := 3.2
const COLS := 18
const ROWS := 17
# 1.31：住院楼向南扩出「旧楼连廊」与三间新房（配液间 / 值班室 / 太平间）。
# ANCHOR_* 固定坐标锚点，使 ROWS 变化后 r0~r9 的所有既有世界坐标完全不变。
const ANCHOR_COLS := 18
const ANCHOR_ROWS := 11
const GRID := [
	"##################",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"###.#####.####.###",
	"#................#",
	"##.#####.####.####",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"##.#####.####.####",
	"#................#",
	"###.#####.####.###",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"#.....#.....#....#",
	"##################"
]
const DOORWAY_CELLS := [[3, 4], [9, 4], [14, 4], [2, 6], [8, 6], [13, 6], [16, 5],
	[2, 10], [8, 10], [13, 10], [3, 12], [9, 12], [14, 12]]
const FURNITURE_MIN_H := 0.34
const FURNITURE_MIN_XZ := 0.18

class AccessStub:
	var KEYS:Dictionary={"ward_key":["307病房"],"duty_key":["后廊"]}
	func reset()->void:pass
	func tick(_delta:float)->void:pass

var building_name := "住院楼"
var access := AccessStub.new()
var equipment := preload("res://scripts/ward_equipment.gd").new()
var calls := preload("res://scripts/night_calls.gd").new()
var puzzles := preload("res://scripts/room_puzzles.gd").new()
var horror = preload("res://scripts/horror_fx.gd").new()
var anomalies = preload("res://scripts/anomaly_fx.gd").new()
var phone := preload("res://scripts/touch_deck.gd").wanted()
var audio: AudioGen
var staged:Dictionary={}
var aim_point:=Vector3.ZERO
var occluders:Array[AABB]=[]
var scare_request:Dictionary={}
var cell_solids:Dictionary={}
var solid_boxes:Array[AABB]=[]
var interactables:Array=[]
var doors:Dictionary={}
var flicker_lamps:Array=[]
var room_lamps:Array=[]
var switches:Array=[]
var lanterns:Array=[]
var dolls:Array=[]
var scare_entity:Node3D
var scare_timer:=0.0
var flags:Dictionary={}
var collected:Array=[]
var journal:Array=[]
var archives:=0
var current_prompt:=""
var signal_doc=null
var signal_clear=null
var signal_prompt=null
var signal_scare=null
var signal_narrate=null
var signal_observe=null
var lights_on:=true
var switch_nodes:Array=[]
var spawn_pos:=Vector3(-20.8, 0, 0.0)
var spawn_yaw:float=-PI/2

# 1.12：先读到交班本，墙上的 307 钥匙才可拿；打开 307 后床头柜钥匙才可拿。
const UNLOCK := {
	"ward_key": ["f:nurse_log"],
	"duty_key": ["d:w307"],
	# 1.31 旧楼支线：先读到值班表，值班室桌上的太平间钥匙才拿得到。
	"morgue_key": ["f:roster_note"],
}
# 1.14 查房异常：随线索进度悄悄出现的“不对劲”，走近对准可上报。
const ANOM_DEFS := [
	{"id": "b1_shoes", "kind": "shoes", "pos": Vector3(-17.4, 0.0, 0.55), "yaw": 0.35, "focus_y": 0.15,
	 "name": "走廊的黑布鞋", "note": "走廊西段多了一双黑布鞋，正对着 301 病房的门。"},
	{"id": "b2_candles", "kind": "candles", "pos": Vector3(1.6, 0.0, 0.5), "yaw": 0.2, "focus_y": 0.2,
	 "name": "走廊的蜡烛", "note": "走廊中段地上立着三支白蜡烛，蜡油还是热的。"},
	{"id": "b3_bowl", "kind": "bowl", "pos": Vector3(-4.9, 0.0, 0.6), "yaw": 0.0, "focus_y": 0.15,
	 "name": "302 门前的香碗", "note": "302 病房门口摆着一只白瓷碗，碗里三炷香烧了一半。"},
	{"id": "b4_cloth", "kind": "cloth", "pos": Vector3(8.9, 0.0, 0.4), "yaw": 0.0, "focus_y": 1.75,
	 "name": "走廊的白布", "note": "走廊东段顶上垂下几条白布，把去路挡了一半。"},
	# 1.31 旧楼连廊与南侧新房
	{"id": "b5_lantern", "kind": "lantern", "pos": Vector3(-4.8, 0.0, 19.2), "yaw": 0.0, "focus_y": 2.34,
	 "name": "连廊的白纸灯笼", "note": "旧楼连廊顶上多出一盏白纸灯笼，纸上写着个「回」字，没有风却在轻轻转。"},
	{"id": "b6_mark", "kind": "mark", "pos": Vector3(17.6, 0.0, 25.9), "yaw": 0.0, "focus_y": 1.30,
	 "name": "太平间的奠字", "note": "太平间里侧墙上多出一个朱红的「奠」字，下面压着一张没写名字的黄纸。"},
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

func _wx(c: float) -> float:
	return (c - float(ANCHOR_COLS) / 2.0 + 0.5) * CELL

func _wz(r: float) -> float:
	return (r - float(ANCHOR_ROWS) / 2.0 + 0.5) * CELL

func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / CELL + float(ANCHOR_COLS) / 2.0)), int(floor(z / CELL + float(ANCHOR_ROWS) / 2.0)))

func step_height(_x: float, _z: float) -> float:
	return 0.0

func is_blocked(x: float, z: float, _feet_y := 0.0) -> bool:
	if x > 39.0: return equipment.vault_blocked(x,z)
	var c := cell_of(x, z)
	if c.y < 0 or c.y >= ROWS or c.x < 0 or c.x >= COLS:
		return true
	if GRID[c.y][c.x] == "#":
		return true
	for d in doors.values():
		if not d["open"] and d["cell"] == c:
			if absf((x - d["pos"].x) if d["axis"] == "v" else (z - d["pos"].z)) < 0.11:
				return true
	for b: AABB in cell_solids.get(c, []):
		if x >= b.position.x and x <= b.position.x + b.size.x and z >= b.position.z and z <= b.position.z + b.size.z:
			return true
	return false

func region_of(c: Vector2i) -> String:
	if c.x >= COLS: return "密档室"
	# 走廊为第 5 行；第 4/6 行是带门洞的隔墙行，站在门洞里也显示为走廊。
	var cx: int = clampi(c.x, 0, COLS - 1)
	if c.y == 5 or ((c.y == 4 or c.y == 6) and GRID[c.y][cx] == "."):
		return "住院楼走廊"
	# 1.31：第 11 行是旧楼连廊，第 10/12 行是其两侧带门洞的隔墙行。
	if c.y == 11 or ((c.y == 10 or c.y == 12) and GRID[c.y][cx] == "."):
		return "旧楼连廊"
	if c.y < 5:
		if c.x <= 5: return "301 病房"
		if c.x <= 11: return "302 病房"
		return "307 病房"
	if c.y < 10:
		if c.x <= 5: return "治疗室"
		if c.x <= 11: return "护士站"
		return "污洗间"
	if c.x <= 5: return "配液间"
	if c.x <= 11: return "值班室"
	return "太平间"

func chapter_goal(got: Array) -> String:
	if not flags.has("nurse_log"): return "去护士站翻看交班本"
	if not got.has("ward_key"): return "取下护士站墙上的 307 钥匙"
	if not doors["w307"].open: return "打开走廊北侧的 307 病房"
	if not got.has("duty_key"): return "在 307 病房床头柜找后廊钥匙"
	if not doors["gate"].open: return "到走廊东端，用值班钥匙开后廊铁门"
	return ""

# ============================== 关卡构建 ==============================

func _floor_zone(room: Node3D, c0: float, c1: float, r0: float, r1: float, mat: Material) -> void:
	var w := (c1 - c0 + 1.0) * CELL
	var d := (r1 - r0 + 1.0) * CELL
	var cx := (_wx(c0) + _wx(c1)) * 0.5
	var cz := (_wz(r0) + _wz(r1)) * 0.5
	B.box(room, Vector3(w, 0.008, d), Vector3(cx, -0.002, cz), P.aged(mat)).name = "struct_floor_zone"

func _build(progress := Callable()) -> void:
	if progress.is_valid(): await progress.call(10, "准备住院楼地面与吊顶")
	var floor_mat := P.surface_m("tile_floor", Vector2(COLS * CELL, ROWS * CELL), Color(0.58, 0.64, 0.62))
	var ceil_mat := P.surface_m("ceiling", Vector2(COLS * CELL, ROWS * CELL), Color(0.59, 0.64, 0.61))
	var trim_mat := B.m("trim", Color(0.10, 0.12, 0.11), 0.82)
	var tile_mat := ShaderMaterial.new()
	tile_mat.shader = preload("res://scripts/vitreous.gdshader")
	var rail_mat := P.get_mat("metal", Vector2(1, 1), Color(0.86, 0.90, 0.88))
	var metal := P.get_mat("metal", Vector2(1, 1), Color(0.78, 0.82, 0.80))
	var dark_wood := P.get_mat("wood", Vector2(1, 1), Color(0.72, 0.62, 0.52))

	var room := Node3D.new()
	add_child(room)

	var amb := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.016, 0.017, 0.020)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6d858f")
	# 1.12：环境压暗，靠手电、顶灯与指示灯分区照明。
	env.ambient_light_energy = 0.24
	var night_sky := Sky.new()
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = load("res://assets/hdri/hospital_room_4k.hdr")
	sky_material.energy_multiplier = 0.106
	night_sky.sky_material = sky_material
	env.sky = night_sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.volumetric_fog_enabled = not phone
	env.volumetric_fog_density = 0.038
	env.volumetric_fog_length = 22.0
	env.volumetric_fog_albedo = Color("839d9c")
	env.volumetric_fog_ambient_inject = 0.16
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

	# 1.31：网格向南扩展后，地面/吊顶需平移到新网格中心（列锚点不变，x 仍为 0）。
	var cz_center := (_wz(0.0) + _wz(float(ROWS - 1))) * 0.5
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(COLS * CELL, ROWS * CELL)
	fl.mesh = pm; fl.material_override = P.aged(floor_mat)
	fl.position.z = cz_center
	room.add_child(fl)
	var cl := MeshInstance3D.new()
	var cm := PlaneMesh.new(); cm.size = Vector2(COLS * CELL, ROWS * CELL)
	cl.mesh = cm; cl.material_override = ceil_mat
	cl.position = Vector3(0.0, 3.5, cz_center); cl.rotation.x = PI
	room.add_child(cl)

	if progress.is_valid(): await progress.call(20, "铺设住院楼走廊")
	_floor_zone(room, 1.0, 16.0, 5.0, 5.0, P.surface_m("terrazzo", Vector2(51.2, 3.2), Color(0.52, 0.58, 0.56)))
	for spec in [[1.0, 5.0, 1.0, 3.0], [7.0, 11.0, 1.0, 3.0], [13.0, 16.0, 1.0, 3.0], [1.0, 5.0, 7.0, 9.0], [13.0, 16.0, 7.0, 9.0]]:
		_floor_zone(room, spec[0], spec[1], spec[2], spec[3],
			P.surface_m("terrazzo_dark", Vector2((spec[1] - spec[0] + 1.0) * CELL, (spec[3] - spec[2] + 1.0) * CELL), Color(0.50, 0.55, 0.53)))
	_floor_zone(room, 7.0, 11.0, 7.0, 9.0, P.surface_m("tile_floor", Vector2(16.0, 9.6), Color(0.58, 0.64, 0.62)))
	# 1.31：旧楼连廊与南侧三间新房的地面分区。
	_floor_zone(room, 1.0, 16.0, 11.0, 11.0, P.surface_m("terrazzo_old", Vector2(51.2, 3.2), Color(0.42, 0.47, 0.46)))
	for spec in [[1.0, 5.0, 13.0, 15.0], [7.0, 11.0, 13.0, 15.0], [13.0, 16.0, 13.0, 15.0]]:
		_floor_zone(room, spec[0], spec[1], spec[2], spec[3],
			P.surface_m("terrazzo_old_room", Vector2((spec[1] - spec[0] + 1.0) * CELL, (spec[3] - spec[2] + 1.0) * CELL), Color(0.40, 0.44, 0.43)))

	if progress.is_valid(): await progress.call(30, "砌筑病房隔墙")
	for r in ROWS:
		var c := 0
		while c < COLS:
			if GRID[r][c] != "#":
				c += 1
				continue
			var start := c
			while c < COLS and GRID[r][c] == "#":
				c += 1
			var n := c - start
			var cx := (_wx(float(start)) + _wx(float(c - 1))) * 0.5
			var cz := _wz(float(r))
			B.box(room, Vector3(n * CELL, 3.5, CELL), Vector3(cx, 1.75, cz),
				P.aged(P.surface("paint", Vector2.ONE, Color(0.92, 0.96, 0.92)), true))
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
	for row in ROWS:
		for col in range(1, COLS - 1):
			if GRID[row][col] != ".":
				continue
			for dir in [-1, 1]:
				if GRID[row][col + dir] == "#":
					B.hospital_wall_finish(room, Vector3(_wx(col) + dir * CELL / 2, 0, _wz(row)), CELL, "v", tile_mat, rail_mat, trim_mat, dir > 0)

	if progress.is_valid(): await progress.call(40, "安装病房门洞过梁")
	for dw in DOORWAY_CELLS:
		B.doorway_header(room, Vector3(_wx(float(dw[0])), 0.0, _wz(float(dw[1]))), CELL, "v" if int(dw[1]) == 5 else "h")

	_build_lights_and_switches(room)
	if progress.is_valid(): await progress.call(48, "悬挂住院楼标牌")
	_build_signs(room)

	_build_doors(room)
	if progress.is_valid(): await progress.call(56, "整理病房与病床")
	_furnish(room, dark_wood, metal)
	if progress.is_valid(): await progress.call(70, "放置病历与钥匙")
	_build_items(room)
	calls.build(room, interactables, 1)
	_build_room_puzzles(room)
	_apply_story_setup()
	horror.setup(room, audio)
	anomalies.setup(self, room, audio, ANOM_DEFS)
	if progress.is_valid(): await progress.call(80, "接通夜间照明")
	_build_night_guides(room)
	_build_indicators(room)
	_build_scare_entity(room)
	if progress.is_valid(): await progress.call(86, "检查通行区域")
	_collect_solid_furniture()
	if progress.is_valid(): await progress.call(89, "调整可视距离")
	if phone:
		await _phone_lod(room, progress)
	_refresh_gates()
	spawn_pos = Vector3(_wx(2.0), 0, _wz(5.0))
	spawn_yaw = -PI / 2

func _power(fixture: Node3D, scale_factor: float) -> void:
	var watts: float = fixture.get_meta("watts")
	var light: SpotLight3D = fixture.get_meta("light")
	var tube: MeshInstance3D = fixture.get_meta("tube")
	if bool(fixture.get_meta("broken", false)):
		scale_factor = 0.0
	if _lamp_fx.has(fixture):
		var st: Dictionary = _lamp_fx[fixture]
		var k: float = clampf(float(st.t) / float(st.dur), 0.0, 1.0)
		var ph: float = float(st.seed) + float(st.t) * 38.0
		var mult := 1.0
		if int(st.mode) == 2:
			mult = 1.0 if sin(ph) > 0.25 and k > 0.35 else (0.42 if sin(ph * 2.3) > 0.0 else 0.04)
			if k < 0.24: mult = 0.03
		else:
			mult = 1.0 if sin(ph) > -0.15 else 0.12
			if sin(ph * 0.37) > 0.72: mult = 0.05
		scale_factor *= mult
	var dim: float = scale_factor if lights_on and watts > 0.0 else 0.0
	light.light_energy = watts * dim * 5.7
	var fill: OmniLight3D = fixture.get_meta("fill")
	fill.light_energy = watts * dim * 0.32
	fill.visible = dim > 0.004 and not phone
	light.visible = dim > 0.004
	tube.material_override.emission_energy_multiplier = dim * 1.92

func _build_lights_and_switches(room: Node3D) -> void:
	# [x, z, 灯管功率, 是否闪烁]：走廊、三间病房、治疗室、护士站、污洗间
	var circuits := [
		[-20.8, 0.0, 0.50, false], [-11.2, 0.0, 0.0, false], [-1.6, 0.0, 0.62, false],
		[8.0, 0.0, 0.0, false], [17.6, 0.0, 0.44, true], [24.0, 0.0, 0.54, false],
		[-20.8, -9.6, 0.46, false], [-14.4, -9.6, 0.0, false],
		[-1.6, -9.6, 0.0, false], [4.8, -9.6, 0.52, true],
		[17.6, -9.6, 0.56, false], [22.4, -9.6, 0.0, false],
		[-20.8, 9.6, 0.44, false], [-14.4, 9.6, 0.0, false],
		[-1.6, 9.6, 0.66, false], [4.8, 9.6, 0.44, false],
		[17.6, 9.6, 0.0, false], [22.4, 9.6, 0.38, true],
		# 1.31 旧楼连廊与南侧三间新房
		[-20.8, 19.2, 0.40, false], [-8.0, 19.2, 0.0, false],
		[4.8, 19.2, 0.46, true], [17.6, 19.2, 0.38, false],
		[-17.6, 28.8, 0.42, false], [1.6, 28.8, 0.52, true],
		[17.6, 28.8, 0.0, false], [22.4, 28.8, 0.34, true],
	]
	for i in circuits.size():
		var spec: Array = circuits[i]
		var x := snappedf(float(spec[0]), 0.6)
		var z := snappedf(float(spec[1]), 0.6)
		var level: float = spec[2]
		var fixture := B.ceiling_lamp(room, Vector3(x, 3.465, z), bool(spec[3]), level > 0)
		fixture.set_meta("watts", level)
		room_lamps.append(fixture)
		if level > 0 and fixture.get_meta("flicker"):
			flicker_lamps.append(fixture)
		_power(fixture, 1.0)
	for s in [[Vector3(-7.2, 1.35, 1.57), PI], [Vector3(-4.8, 1.35, 4.83), 0.0]]:
		var sw := B.wall_switch(room, s[0], float(s[1]))
		switch_nodes.append(sw)
		switches.append({"pos": s[0], "node": sw})

func _build_signs(room: Node3D) -> void:
	# 走廊指示与病房标牌：白底绿字铁牌，暗场下仍可辨认方向
	B.wall_board(room, Vector3(-6.4, 1.86, 1.568), 1.5, 0.72, PI, "住院楼三层 · 夜间查房")
	B.wall_board(room, Vector3(8.0, 1.86, -1.568), 1.5, 0.72, 0.0, "查房记录")
	B.wall_board(room, Vector3(4.6, 1.78, 4.832), 1.34, 0.62, 0.0, "护士站 · 交班")
	B.wall_board(room, Vector3(1.6, 2.52, -1.57), 1.9, 0.5, 0.0, "")
	B.exit_sign(room, Vector3(25.55, 2.86, 0.0), -PI / 2)
	B.exit_sign(room, Vector3(-24.0, 2.86, -1.57))
	B.wall_clock(room, Vector3(-12.6, 2.48, -1.57))
	B.vent(room, Vector3(-6.5, 2.94, -1.57))
	B.vent(room, Vector3(9.6, 2.94, 1.57), PI)
	# 病房门牌（含 1.31 旧楼三间新房的门牌）
	for spec in [[-17.6, -4.83, "301 病房"], [1.6, -4.83, "302 病房"], [17.6, -4.83, "307 病房"],
			[-20.8, 4.83, "治疗室"], [14.4, 4.83, "污洗间"],
			[-17.6, 23.95, "配液间"], [1.6, 23.95, "值班室"], [17.6, 23.95, "太平间"]]:
		var g := Node3D.new()
		g.position = Vector3(spec[0], 2.62, spec[1])
		g.rotation.y = 0.0 if spec[1] < 0 else PI
		room.add_child(g)
		B.box(g, Vector3(0.62, 0.19, 0.02), Vector3.ZERO, B.m("ward_plate", Color(0.16, 0.33, 0.30), 0.55, 0.06, null, Color(0.42, 0.66, 0.6), 0.24))
		B.label3d(g, str(spec[2]), Vector3(0, 0, 0.013), 0, 0.085, Color("e8e4cf"))

func _build_night_guides(room: Node3D) -> void:
	var guides := [
		[Vector3(-24.5, 2.35, 0.0), 0.30, 6.2],
		[Vector3(23.2, 2.35, 0.0), 0.32, 6.0],
		[Vector3(-1.6, 2.35, 0.0), 0.22, 5.4],
		[Vector3(-1.6, 2.35, 9.6), 0.22, 5.0],
		[Vector3(17.6, 2.35, -12.2), 0.2, 4.8],
		# 1.31 旧楼连廊与南侧新房
		[Vector3(-14.4, 2.35, 19.2), 0.22, 5.2],
		[Vector3(14.4, 2.35, 19.2), 0.22, 5.2],
		[Vector3(1.6, 2.35, 28.8), 0.20, 5.0],
		[Vector3(17.6, 2.35, 30.0), 0.18, 4.6],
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
	# 1.12 走廊与房间里的微弱指示灯：自发光牌 + 两盏极弱冷光，照亮门牌不照亮整条走廊。
	var specs := [
		[Vector3(-22.0, 2.42, -1.53), Color("e0673f"), false, "治疗室", 0.0],
		[Vector3(-7.6, 2.42, -1.53), Color("4fd08a"), false, "安全出口", 0.0],
		[Vector3(19.6, 2.42, -1.53), Color("4fd08a"), false, "", 0.0],
		[Vector3(23.3, 2.52, -1.53), Color("4fd08a"), true, "后廊", 0.0],
		[Vector3(4.6, 2.46, 4.86), Color("e0673f"), true, "护士站", 0.0],
		[Vector3(17.6, 2.34, -14.28), Color("e0673f"), false, "307", 0.0],
		# 1.31 旧楼连廊与南侧三间新房
		[Vector3(-1.6, 2.42, 17.66), Color("4fd08a"), false, "旧楼连廊", 0.0],
		[Vector3(-19.2, 2.42, 23.94), Color("e0673f"), false, "配液", 0.0],
		[Vector3(1.6, 2.42, 23.94), Color("4fd08a"), true, "值班室", 0.0],
		[Vector3(19.6, 2.42, 23.94), Color("e0673f"), false, "太平间", 0.0],
	]
	for s in specs:
		_make_indicator(room, s[0], s[1], bool(s[2]), str(s[3]), float(s[4]))

func _make_indicator(room: Node3D, pos: Vector3, col: Color, with_light: bool, text: String, yaw: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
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
		var node = it.get("node", null)
		if node != null and is_instance_valid(node):
			node.visible = _unlocked(it) and not bool(it.get("taken", false))
	_sync_puzzle_visuals()

func _narrate(id: String) -> void:
	if signal_narrate != null:
		signal_narrate.call(id)

func _queue_fx(id: String, delay: float, fn: Callable) -> void:
	for ev in _event_timers:
		if str(ev.id) == id:
			return
	_event_timers.append({"id": id, "t": delay, "fn": fn})

func _fx_tray_drop() -> void:
	horror.drop(Vector3(6.7, 1.02, 10.35), "tray", "extra_clatter")
	audio.at("extra_whisper", Vector3(6.4, 1.5, 10.2), 0.55, 120)
	horror_flicker(Vector3(4.8, 3.2, 9.6), 1.8, false)
	if signal_observe != null:
		signal_observe.call("护士站里的不锈钢治疗盘，自己滑到了地上。")

func _fx_ward_room() -> void:
	horror.drop(Vector3(17.2, 1.3, -12.2), "bottle", "extra_clatter")
	horror_flicker(Vector3(17.6, 3.2, -10.0), 1.9, false)
	audio.at("extra_whisper", Vector3(17.4, 1.6, -12.0), 0.55, 120)

func _fx_duty_burst() -> void:
	horror_flicker(Vector3(17.6, 3.2, -0.6), 1.5, true)
	audio.at("extra_whisper", Vector3(20.0, 1.5, 0.2), 0.55, 150)

func _after_progress(id: String) -> void:
	_refresh_gates()
	match id:
		"nurse_log":
			_narrate("c1_nurse_log")
			_queue_fx("tray_drop", 1.3, _fx_tray_drop)
			_queue_fx("anom_nurse", 3.2, _spawn_anomaly)
			_queue_fx("c1_nurse_hum", 5.2, _fx_nurse_hum)
		"ward_key":
			_narrate("c1_ward_key")
			_queue_fx("anom_key", 2.0, _spawn_anomaly)
			_queue_fx("c1_wheel_roll", 1.8, _fx_wheel_roll)
			_queue_fx("c1_ward_knock", 4.6, _fx_ward_knock)
		"w307":
			_narrate("c1_ward_open")
			_queue_fx("ward_room", 1.4, _fx_ward_room)
			_queue_fx("anom_307", 3.0, _spawn_anomaly)
			_queue_fx("c1_307_figure", 3.2, _fx_307_figure)
		"duty_key":
			_narrate("c1_duty_key")
			_queue_fx("duty_burst", 1.2, _fx_duty_burst)
			_queue_fx("anom_duty", 2.8, _spawn_anomaly)
			_queue_fx("c1_musicbox", 3.0, _fx_musicbox)
		"gate":
			_narrate("c1_gate_open")
			_queue_fx("c1_gate_figure", 0.7, _fx_gate_figure)
		# 1.31 旧楼可选调查线的进度事件
		"supply_log":
			_queue_fx("c2_supply_drop", 1.4, _fx_supply_drop)
			_queue_fx("anom_supply", 3.0, _spawn_anomaly)
		"roster_note":
			_queue_fx("c2_roster", 1.6, _fx_roster)
			_queue_fx("anom_roster", 3.4, _spawn_anomaly)
		"morgue_key":
			_queue_fx("c2_key", 1.2, _fx_morgue_key)
		"morgue_tag":
			_queue_fx("c2_tag", 1.0, _fx_morgue_tag)
		"w_morgue":
			_queue_fx("c2_morgue_open", 0.9, _fx_morgue_open)

# ---- 1.20 新增惊吓（lostwave CC0 音效 / 配乐） ----
func _scare_in_front(camera: Camera3D, delay: float, msg: String) -> void:
	if camera == null:
		return
	var fp := horror.open_spot(self, camera)
	scare_request = {"delay": delay, "pos": fp, "msg": msg}

func _fx_nurse_hum() -> void:
	horror.hum(Vector3(21.5, 1.5, 0.6), 0.34)
	if signal_observe != null:
		signal_observe.call("走廊尽头，有人轻轻哼着儿歌。")

func _fx_wheel_roll() -> void:
	horror.roll_wheelchair(Vector3(-8,0,0.9), -PI/2, 1.5)
	audio.at("sc_scrape", Vector3(-8.0, 0.6, 0.9), 0.58, 120)
	audio.at("sc_impact", Vector3(12.6, 0.8, 1.1), 0.42, 120)
	horror_flicker(Vector3(4.0, 3.2, 0.0), 2.2, true)
	audio.at("sc_fluorescent", Vector3(4.0, 2.9, 0.0), 0.36, 200)
	if signal_observe != null:
		signal_observe.call("走廊里，一辆轮椅自己滑出去半米，撞在墙上停住了。")

func _fx_ward_knock() -> void:
	var dp: Vector3 = doors["w307"]["pos"]
	audio.at("knock", Vector3(dp.x, 1.3, dp.z), 0.72, 120)
	horror.slam(Vector3(dp.x, 1.2, dp.z - 0.3), 0.78)
	audio.at("sc_drip", Vector3(doors["wash"]["pos"].x, 0.8, doors["wash"]["pos"].z), 0.44, 200)
	horror_flicker(Vector3(17.6, 3.2, -0.6), 2.0, false)
	if signal_observe != null:
		signal_observe.call("307 的门，从里面被敲了三下。")

func _fx_307_figure() -> void:
	horror.whisper_at(Vector3(16.8, 1.5, -11.0), 0.55)
	horror.apparition(Vector3(18.9, 0.0, -12.6), PI, 5.0)
	horror.stinger("3", 0.5)
	audio.at("sc_murmur", Vector3(17.2, 1.4, -13.4), 0.42, 300)
	if signal_observe != null:
		signal_observe.call("窗帘动了一下，屋里多出一个站着的人影。")

func _fx_musicbox() -> void:
	if audio != null:
		audio.start_music("m_musicbox", 0.34)
		audio.scare_cue("sc_vhs", 0.3)
	_queue_fx("c1_musicbox_stop", 13.0, func():
		if audio != null:
			audio.stop_music()
	)
	if signal_observe != null:
		signal_observe.call("不知哪里，传来一阵发条音乐盒的声音。")

func _fx_gate_figure() -> void:
	var gp: Vector3 = doors["gate"]["pos"]
	horror.slam(Vector3(gp.x, 1.2, gp.z), 0.84)
	horror.apparition(Vector3(gp.x - 1.4, 0.0, gp.z + 0.3), 0.0, 5.0)
	horror.stinger("3", 0.5)

# ---- 1.31 旧楼调查线的进度惊吓 ----
func _fx_supply_drop() -> void:
	horror.drop(Vector3(-18.4, 0.9, 27.6), "bottle", "extra_clatter")
	horror_flicker(Vector3(-17.6, 3.2, 28.8), 1.7, false)
	if signal_observe != null:
		signal_observe.call("配液间里，一只空药瓶自己从架子上滚了下来。")

func _fx_roster() -> void:
	horror.whisper_at(Vector3(0.0, 1.5, 30.0), 0.5)
	horror_flicker(Vector3(1.6, 3.2, 28.8), 1.9, false)
	audio.at("sc_vhs", Vector3(1.6, 1.5, 28.8), 0.34, 200)
	if signal_observe != null:
		signal_observe.call("值班室的台灯闪了一下，值班表上的名字少了一个。")

func _fx_morgue_key() -> void:
	horror.stinger("2", 0.42)
	audio.at("sc_scrape", Vector3(17.6, 1.2, 23.94), 0.4, 160)
	if signal_observe != null:
		signal_observe.call("连廊那头，太平间的门被谁敲了一下。")

func _fx_morgue_tag() -> void:
	horror.slam(Vector3(18.5, 1.2, 32.9), 0.8)
	horror.stinger("3", 0.5)
	horror.whisper_at(Vector3(17.6, 1.5, 30.4), 0.55)
	if signal_observe != null:
		signal_observe.call("冷柜里，有人很轻地咳了一声。")

func _fx_morgue_open() -> void:
	horror.hum(Vector3(18.0, 1.5, 28.8), 0.32)
	horror_flicker(Vector3(17.6, 3.2, 28.8), 2.1, true)
	audio.at("sc_fluorescent", Vector3(17.6, 2.9, 28.8), 0.34, 200)
	if signal_observe != null:
		signal_observe.call("太平间的冷气顺着连廊漫了出去。")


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

# 1.14：某处是否被顶灯照亮（供玩家紧张值判定）。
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

func guide_target() -> Dictionary:
	if not staged.is_empty():
		return {}
	if not flags.has("nurse_log"):
		return _find_item("nurse_log")
	if not collected.has("ward_key"):
		return _find_item("ward_key")
	if not doors["w307"].open:
		return {"pos": doors["w307"].pos}
	if not collected.has("duty_key"):
		return _find_item("duty_key")
	if not doors["gate"].open:
		return {"pos": doors["gate"].pos}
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
			_narrate("c1_intro")
	if not _fx_done.has("c1_watch1") and ppos.x > -2.0 and ppos.x < 8.5 and absf(ppos.z) < 1.8:
		_fx_done["c1_watch1"] = true
		horror.apparition(Vector3(16.9, 0.0, 0.45), PI, 10.0)
		horror_flicker(Vector3(17.6, 3.2, 0.0), 2.0, false)
		audio.at("extra_whisper", Vector3(12.0, 1.5, 0.2), 0.6, 120)
		_narrate("c1_figure")
	if not _fx_done.has("c1_watch2") and collected.has("duty_key") and ppos.x > 15.5 and absf(ppos.z) < 1.8:
		_fx_done["c1_watch2"] = true
		horror.apparition(Vector3(23.4, 0.0, 0.8), 0.0, 11.0)
		horror_flicker(Vector3(23.6, 3.2, 0.0), 2.2, false)
		_narrate("c1_figure")
	# 1.20 新增：走廊西段背后脚步 / 307 门口贴脸 / 西端人影 / 病床边贴脸（各只触发一次）
	if flags.has("nurse_log") and not _fx_done.has("c1_behind1"):
		if ppos.x > -13.0 and ppos.x < -3.0 and absf(ppos.z) < 1.9:
			_fx_done["c1_behind1"] = true
			horror.behind(camera)
			horror_flicker(Vector3(-8.0, 3.2, 0.0), 1.8, false)
			if signal_observe != null:
				signal_observe.call("身后有脚步声。可回头，走廊是空的。")
	if flags.has("nurse_log") and not _fx_done.has("c1_jump_307"):
		var wd: Vector3 = doors["w307"]["pos"]
		if Vector2(ppos.x - wd.x, ppos.z - wd.z).length() < 2.6:
			_fx_done["c1_jump_307"] = true
			_scare_in_front(camera, 0.16, "307 的门缝里，有一只眼睛正看着你。")
	# 取到 307 钥匙走回走廊，迎面出现一个没有手电的“值班人员”。
	if flags.has("ward_key") and not _fx_done.has("c1_double") and absf(ppos.z) < 1.55 and absf(ppos.x) < 4.0:
		_fx_done["c1_double"] = true
		if horror.request_double.is_valid(): horror.request_double.call()
	if flags.has("ward_key") and not _fx_done.has("c1_watch3"):
		if ppos.x > -12.5 and ppos.x < -8.5 and absf(ppos.z) < 1.9:
			_fx_done["c1_watch3"] = true
			horror.apparition(Vector3(-16.5, 0.0, 0.45), 0.0, 10.0)
			horror_flicker(Vector3(-13.0, 3.2, 0.0), 2.0, false)
			horror.whisper_at(Vector3(-14.5, 1.5, 0.3), 0.55)
			if signal_observe != null:
				signal_observe.call("走廊西头，像是站着一个人。")
	if doors["w307"].open and not _fx_done.has("c1_jump_bed"):
		if Vector2(ppos.x - 17.7, ppos.z + 13.22).length() < 2.3:
			_fx_done["c1_jump_bed"] = true
			_scare_in_front(camera, 0.18, "床上那团黑影，慢慢坐了起来。")
	# 1.31 旧楼连廊与南侧新房的专属惊吓（各只触发一次）
	if not _fx_done.has("c2_wing_enter") and ppos.z > 17.2 and ppos.z < 21.0 and absf(ppos.x) < 22.0:
		_fx_done["c2_wing_enter"] = true
		horror.apparition(Vector3(22.0, 0.0, 19.2), -PI / 2, 9.0)
		horror_flicker(Vector3(17.6, 3.2, 19.2), 1.8, false)
		if signal_observe != null:
			signal_observe.call("连廊尽头，有个提着灯笼的人影一闪就没了。")
	if not _fx_done.has("c2_wing_behind") and ppos.z > 17.2 and ppos.x < -8.0:
		_fx_done["c2_wing_behind"] = true
		horror.steps_behind(camera)
		audio.at("sc_whisper1", Vector3(-16.0, 1.5, 19.2), 0.42, 200)
		if signal_observe != null:
			signal_observe.call("连廊西段，身后多了一串湿脚印。")
	if not _fx_done.has("c2_supply_jump") and Vector2(ppos.x + 17.6, ppos.z - 27.2).length() < 2.4:
		_fx_done["c2_supply_jump"] = true
		_scare_in_front(camera, 0.18, "药架的玻璃门里，映出一个不在这里的人。")
	if not _fx_done.has("c2_duty_watch") and ppos.z > 24.0 and ppos.x > -6.0 and ppos.x < 9.0:
		_fx_done["c2_duty_watch"] = true
		horror.apparition(Vector3(7.6, 0.0, 31.0), PI / 2, 8.0)
		horror.whisper_at(Vector3(4.0, 1.5, 29.6), 0.48)
	if doors["w_morgue"].open and not _fx_done.has("c2_morgue_cold") and ppos.z > 24.0 and ppos.x > 13.0:
		_fx_done["c2_morgue_cold"] = true
		_scare_in_front(camera, 0.22, "冷柜第三格的玻璃上，贴着一张脸。")
	_update_guide(t)

func _build_doors(room: Node3D) -> void:
	var specs := [
		{"id": "w301", "c": 3, "r": 4, "axis": "h", "name": "301 病房", "need": "", "locked": "", "open": ""},
		{"id": "w302", "c": 9, "r": 4, "axis": "h", "name": "302 病房", "need": "", "locked": "", "open": ""},
		{"id": "w307", "c": 14, "r": 4, "axis": "h", "name": "307 病房", "need": "ward_key",
			"locked": "门把上缠着一圈红绳，打的是死结。旁边钉着块小木牌：「307 · 钥匙在护士站」。",
			"open": "红绳自己松开了。307 病房里有股很重的香灰味，床头的小灯不知何时亮着。"},
		{"id": "treat", "c": 2, "r": 6, "axis": "h", "name": "治疗室", "need": "", "locked": "", "open": ""},
		{"id": "station", "c": 8, "r": 6, "axis": "h", "name": "护士站", "need": "", "locked": "", "open": ""},
		{"id": "wash", "c": 13, "r": 6, "axis": "h", "name": "污洗间", "need": "", "locked": "", "open": ""},
		{"id": "gate", "c": 16, "r": 5, "axis": "v", "name": "后廊铁门", "need": "duty_key",
			"locked": "铁门从另一侧锁着。锁孔是老式三棱锁，门牌上写着「后廊 · 值班钥匙」。",
			"open": "值班钥匙转了半圈，铁门开了。门后是通往旧楼的连廊，白灯笼在雾里晃了一下。\n\n【第一章完成】", "clear": true},
		# 1.31 旧楼连廊南侧三间新房：只有太平间上锁，钥匙藏在值班室。
		{"id": "w_supply", "c": 3, "r": 12, "axis": "h", "name": "配液间", "need": "", "locked": "",
			"open": "配液间的门轴锈得厉害，推开时发出很长的一声。里面一排药架，标签全是手写的。"},
		{"id": "w_duty", "c": 9, "r": 12, "axis": "h", "name": "值班室", "need": "", "locked": "",
			"open": "值班室里还亮着一盏台灯，桌上摊着没写完的值班表，笔尖的墨迹没干。"},
		{"id": "w_morgue", "c": 14, "r": 12, "axis": "h", "name": "太平间", "need": "morgue_key",
			"locked": "门上挂着一把小铜锁，锁牌写着「太平间 · 钥匙在值班室」。门缝里透出一股冷气。",
			"open": "铜锁弹开。太平间的冷柜有一格是空的，柜门从里面虚掩着。"},
	]
	for s in specs:
		var tex: Texture = G.sign_tex(s["name"], "", Color(0.86, 0.68, 0.38))
		var leaf: MeshInstance3D = B.door_frame(room, Vector3(_wx(float(s["c"])), 0, _wz(float(s["r"]))), CELL * 0.90, s["axis"], tex)
		B.label3d(leaf, str(s["name"]), Vector3(0, 1.01, -0.081), PI, 0.142, Color("f6e4bb"))
		doors[s["id"]] = {
			"id": s["id"], "cell": Vector2i(int(s["c"]), int(s["r"])), "axis": s["axis"],
			"name": s["name"], "need": s["need"], "locked": s["locked"],
			"open_text": s["open"], "clear": bool(s.get("clear", false)),
			"pos": Vector3(_wx(float(s["c"])), 1.2, _wz(float(s["r"]))),
			"open": false, "leaf": leaf, "leaf_rot": leaf.rotation.y
		}

func _furnish(room: Node3D, dark_wood: Material, _metal: Material) -> void:
	# 301 病房：三张铁床、床头柜、输液架与隔帘
	for x in [-23.4, -20.2, -17.0]:
		B.bed(room, Vector3(x, 0, -12.5))
		Models.instance("nightstand", room, Vector3(x + 0.92, 0, -13.25), 0, 0.69, 0.54, 0.49)
		Art.stand(room, Vector3(x - 0.74, 0, -12.95))
	for x in [-21.8, -18.6]:
		Art.drape(room, Vector3(x, 2.62, -12.98), 2.66, "z")
	Models.instance("wood_chair", room, Vector3(-11.0, 0, -13.3), 0.4, 0.85)
	B.wall_board(room, Vector3(-20.2, 1.9, -14.34), 1.4, 0.72, 0.0, "301 病房 · 住院须知")
	# 302 病房：两张床 + 轮椅 + 多出来的纸扎童女
	for x in [-3.4, 1.4]:
		B.bed(room, Vector3(x, 0, -12.5))
		Models.instance("nightstand", room, Vector3(x + 0.92, 0, -13.25), 0, 0.69, 0.54, 0.49)
		Art.stand(room, Vector3(x - 0.74, 0, -12.95))
	Art.drape(room, Vector3(-1.0, 2.62, -12.98), 2.66, "z")
	Models.instance("wheelchair", room, Vector3(-5.6, 0, -6.6), 0.5, 0.95)
	var doll := B.paper_doll(room, Vector3(6.0, 0, -12.9), PI)
	dolls.append(doll)
	B.wall_board(room, Vector3(-1.0, 1.9, -14.34), 1.4, 0.72, 0.0, "302 病房 · 探视须知")
	# 307 病房：一张床、床头柜、氧气瓶、白灯笼
	B.bed(room, Vector3(16.8, 0, -12.5))
	Models.instance("nightstand", room, Vector3(17.72, 0, -13.25), 0, 0.69, 0.54, 0.49)
	Art.stand(room, Vector3(16.06, 0, -12.95))
	Art.oxygen(room, Vector3(15.0, 0, -13.9))
	Models.instance("wood_chair", room, Vector3(21.6, 0, -13.4), -0.5, 0.85)
	var l1 := B.lantern(room, Vector3(21.8, 2.78, -9.4))
	lanterns.append(l1)
	B.wall_board(room, Vector3(19.2, 1.88, -14.34), 1.3, 0.7, 0.0, "307 病房 · 特级护理")
	# 护士站：工作台、药柜、病历柜、候诊沙发
	Art.station(room, 1.2, 9.2, PI, "护士站")
	Models.instance("drawer_cabinet", room, Vector3(7.7, 0, 14.02), PI, 0.9, 0.95, 0.55)
	Models.instance("medbox", room, Vector3(7.6, 0.9, 14.02), PI, 0.24, 0.4, 0.28)
	for i in 4:
		Art.vial(room, Vector3(6.85 + i * 0.05, 0.9, 13.92 - i * 0.13), i)
	Models.instance("steel_shelves", room, Vector3(-5.4, 0, 13.7), PI, 1.8, 1.3, 0.48)
	Models.instance("sofa", room, Vector3(8.6, 0, 6.2), 0.2, 0.86, 2.0, 0.85)
	Models.instance("wood_chair", room, Vector3(3.6, 0, 10.4), 0.9, 0.85)
	# 治疗室：治疗车、输液架、器械柜
	B.treatment_cart(room, Vector3(-18.2, 0, 8.8), -0.3)
	Art.stand(room, Vector3(-22.6, 0, 7.5))
	Art.stand(room, Vector3(-16.4, 0, 12.6))
	Models.instance("drawer_cabinet", room, Vector3(-24.85, 0, 13.6), 0, 0.9, 1.1, 0.56)
	Models.instance("medbox", room, Vector3(-24.75, 0.9, 13.6), 0, 0.25, 0.42, 0.29)
	for i in 5:
		Art.vial(room, Vector3(-23.2 + i * 0.17, 0.9, 13.62), i)
	B.wall_board(room, Vector3(-20.8, 1.86, 4.868), 1.4, 0.72, PI, "治疗室 · 夜间加药")
	# 污洗间：被服架、推车、垃圾桶
	Models.instance("steel_shelves", room, Vector3(16.2, 0, 13.72), PI, 1.8, 1.3, 0.48)
	Models.instance("cart", room, Vector3(21.6, 0, 8.2), 0.4, 0.92, 0.86, 0.55)
	Models.instance("trash", room, Vector3(23.9, 0, 13.4), 0, 0.47, 0.31, 0.31)
	Models.instance("steel_shelves", room, Vector3(24.4, 0, 7.4), -PI / 2, 1.8, 1.3, 0.48)
	# 走廊：长椅、轮椅、污物车，靠墙摆放保留中线通行
	Models.instance("bench", room, Vector3(-12.2, 0, -1.28), PI, 0.82, 2.36, 0.54)
	Models.instance("bench", room, Vector3(7.0, 0, 1.28), 0.0, 0.82, 2.36, 0.54)
	Models.instance("wheelchair", room, Vector3(-10.0, 0, 1.12), 0.35, 0.95)
	Models.instance("cart", room, Vector3(4.4, 0, -1.22), PI, 0.92, 0.86, 0.55)
	Models.instance("wood_chair", room, Vector3(20.4, 0, 1.24), 0.3, 0.85)
	Models.instance("wheelchair", room, Vector3(12.6, 0, 1.1), -0.4, 0.95)
	_furnish_old_wing(room, dark_wood)

# 1.31：旧楼连廊（r11）与南侧三间新房（r13~r15）的陈设。
# 所有大件都靠墙或贴后墙摆放，中线保持 1.6m 以上通行宽度。
func _furnish_old_wing(room: Node3D, dark_wood: Material) -> void:
	# ---- 旧楼连廊 ----
	B.pipes(room, Vector3(-1.6, 3.12, 17.85), 46.0, "x")
	B.wall_board(room, Vector3(-6.4, 1.86, 17.66), 1.9, 0.72, 0.0, "旧楼连廊 · 夜间封闭")
	B.exit_sign(room, Vector3(25.55, 2.86, 19.2), -PI / 2)
	Models.instance("bench", room, Vector3(-14.4, 0, 17.95), 0.0, 0.82, 2.36, 0.54)
	Models.instance("bench", room, Vector3(9.6, 0, 20.45), PI, 0.82, 2.36, 0.54)
	Models.instance("cart", room, Vector3(4.8, 0, 17.95), 0.0, 0.92, 0.86, 0.55)
	B.stretcher(room, Vector3(-2.0, 0, 20.4))
	Models.instance("wheelchair", room, Vector3(-20.0, 0, 20.4), -0.4, 0.95)
	lanterns.append(B.lantern(room, Vector3(-8.0, 2.78, 19.2)))
	lanterns.append(B.lantern(room, Vector3(14.4, 2.78, 19.2)))
	# ---- 配液间（c1~5） ----
	Models.instance("steel_shelves", room, Vector3(-23.0, 0, 32.4), PI, 1.8, 1.3, 0.48)
	Models.instance("steel_shelves", room, Vector3(-19.4, 0, 32.4), PI, 1.8, 1.3, 0.48)
	B.medicine_cabinet(room, Vector3(-14.4, 0, 32.9), PI)
	B.sink(room, Vector3(-11.4, 0, 32.6), -PI / 2)
	B.treatment_cart(room, Vector3(-17.6, 0, 27.2), 0.4)
	Models.instance("drawer_cabinet", room, Vector3(-24.2, 0, 26.0), 0, 0.9, 1.1, 0.56)
	for i in 6:
		Art.vial(room, Vector3(-22.6 + float(i) * 0.16, 1.02, 32.3), i)
	B.wall_board(room, Vector3(-17.6, 1.86, 23.94), 1.5, 0.72, 0.0, "配液间 · 夜间配药登记")
	B.task_light(room, Vector3(-17.6, 1.5, 26.6))
	# ---- 值班室（c7~11） ----
	B.desk(room, Vector3(0.0, 0, 28.4), 2.2, 0.9, dark_wood)
	Models.instance("wood_chair", room, Vector3(0.2, 0, 26.9), PI, 0.85)
	Models.instance("drawer_cabinet", room, Vector3(-5.2, 0, 32.6), 0, 0.9, 1.1, 0.56)
	Models.instance("sofa", room, Vector3(7.0, 0, 31.0), -PI / 2, 0.86, 2.0, 0.85)
	B.task_light(room, Vector3(-0.6, 1.5, 28.4), false)
	B.monitor(room, Vector3(1.5, 0.9, 28.4), 0.0)
	B.wall_clock(room, Vector3(1.6, 2.48, 23.94), PI)
	B.notice_wall(room, Vector3(4.8, 1.6, 23.94), 3.0, "h", 7)
	B.wall_board(room, Vector3(1.6, 1.86, 33.5), 1.5, 0.72, PI, "值班室 · 交接班")
	# ---- 太平间（c13~16） ----
	var steel := B.m("morgue_steel", Color(0.62, 0.68, 0.67), 0.42, 0.62)
	var seam := B.m("morgue_seam", Color(0.14, 0.17, 0.17), 0.8)
	var handle := B.m("morgue_handle", Color(0.72, 0.76, 0.72), 0.35, 0.7)
	for i in 4:
		var cx2 := 14.0 + float(i) * 1.5
		B.box(room, Vector3(1.36, 2.1, 0.78), Vector3(cx2, 1.05, 32.9), steel)
		for j in 2:
			B.box(room, Vector3(1.2, 0.03, 0.02), Vector3(cx2, 0.55 + float(j) * 0.95, 33.31), seam)
			B.cyl(room, 0.035, 0.06, Vector3(cx2 + 0.48, 0.9 + float(j) * 0.95, 33.33), handle, 10, Vector3(PI / 2, 0, 0))
	B.stretcher(room, Vector3(18.0, 0, 27.2))
	B.red_curtain(room, Vector3(17.6, 0, 23.94), 4.4, 2.2)
	B.pipes(room, Vector3(18.0, 3.12, 29.6), 9.0, "x")
	Models.instance("trash", room, Vector3(24.4, 0, 25.4), 0, 0.47, 0.31, 0.31)
	lanterns.append(B.lantern(room, Vector3(20.8, 2.78, 25.6)))
	B.wall_board(room, Vector3(20.8, 1.86, 23.94), 1.4, 0.72, 0.0, "太平间 · 冷藏登记")

# ---- 道具载体：与序章一样全部是真实可交互载体，无发光提示方块 ----
func _paper_carrier(g: Node3D) -> void:
	var chart := B.m("chart_page", Color(1, 1, 1), 0.96, 0.02, G.chart_tex())
	B.box(g, Vector3(0.30, 0.006, 0.38), Vector3(0, 0.003, 0), chart, Vector3(0, 0.07, 0))
	B.box(g, Vector3(0.12, 0.004, 0.045), Vector3(0.05, 0.009, 0.12), B.m("red_stamp", Color(0.62, 0.12, 0.09), 0.9))

func _ledger_carrier(g: Node3D) -> void:
	var cover := B.m("ledger_cover", Color(0.24, 0.14, 0.10), 0.85)
	var chart := B.m("chart_page", Color(1, 1, 1), 0.96, 0.02, G.chart_tex())
	B.box(g, Vector3(0.34, 0.016, 0.44), Vector3(0, 0.008, 0), cover)
	B.box(g, Vector3(0.31, 0.024, 0.41), Vector3(0.006, 0.012, 0), chart)
	B.box(g, Vector3(0.03, 0.022, 0.44), Vector3(-0.16, 0.011, 0), cover)
	B.box(g, Vector3(0.13, 0.003, 0.05), Vector3(0.06, 0.025, 0.13), B.m("red_stamp", Color(0.62, 0.12, 0.09), 0.9))

func _key_carrier(g: Node3D) -> void:
	var brass := B.m("worn_brass", Color("d5ae6c"), 0.42, 0.44, null, Color("b98b45"), 0.30)
	B.torus(g, 0.026, 0.005, Vector3(-0.075, 0.012, 0), brass, Vector3(PI / 2, 0, 0))
	B.tube(g, 0.006, Vector3(-0.05, 0.012, 0), Vector3(0.05, 0.012, 0), brass, 10)
	B.box(g, Vector3(0.012, 0.01, 0.024), Vector3(0.026, 0.012, 0.014), brass)
	B.box(g, Vector3(0.012, 0.01, 0.018), Vector3(0.044, 0.012, 0.011), brass)
	B.box(g, Vector3(0.07, 0.006, 0.03), Vector3(0.005, 0.02, 0.0), B.m("tag_paper", Color("d9cfb4"), 0.95))

func _keyboard_carrier(g: Node3D) -> void:
	# 墙上的钥匙板：木板 + 挂钩 + 挂着的 307 钥匙
	var wood := P.get_mat("wood", Vector2(1, 1), Color("7c6b52"))
	B.box(g, Vector3(0.44, 0.32, 0.025), Vector3(0, 0, -0.014), wood)
	B.box(g, Vector3(0.5, 0.02, 0.04), Vector3(0, 0.17, -0.006), B.m("hook_steel", Color("8c938b"), 0.4, 0.6))
	for i in 3:
		var hx := -0.14 + i * 0.14
		B.tube(g, 0.006, Vector3(hx, 0.1, 0.0), Vector3(hx, 0.1, 0.045), B.m("hook_steel", Color("8c938b"), 0.4, 0.6), 8)
		B.cyl(g, 0.009, 0.012, Vector3(hx, 0.1, 0.045), B.m("hook_steel", Color("8c938b"), 0.4, 0.6), 10, Vector3(PI / 2, 0, 0))
	var brass := B.m("worn_brass", Color("d5ae6c"), 0.42, 0.44)
	B.torus(g, 0.024, 0.005, Vector3(-0.14, 0.068, 0.05), brass, Vector3(0, 0, PI / 2))
	B.box(g, Vector3(0.02, 0.085, 0.008), Vector3(-0.14, 0.01, 0.05), brass)
	B.box(g, Vector3(0.034, 0.014, 0.01), Vector3(-0.122, -0.02, 0.05), brass)
	B.box(g, Vector3(0.052, 0.026, 0.004), Vector3(-0.14, 0.06, 0.058), B.m("tag_paper", Color("d9cfb4"), 0.95))
	B.label3d(g, "307", Vector3(-0.14, 0.06, 0.062), 0, 0.022, Color("2b221b"))

func _item(room: Node3D, id: String, pos: Vector3, carrier: String, rot_y: float, hint: String, title: String, text: String, kind := "doc", once := false, scare := "", archive := false) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = rot_y
	match carrier:
		"paper": _paper_carrier(holder)
		"ledger": _ledger_carrier(holder)
		"key": _key_carrier(holder)
		"keyboard": _keyboard_carrier(holder)
	room.add_child(holder)
	if kind == "key":
		# 钥匙微光：暗场里给一点暖色高光，方便找到。
		var gl := B.light(holder, Vector3(0, 0.16, 0), Color("ffc070"), 0.075, 0.55)
		gl.light_specular = 0.2
	interactables.append({
		"id": id, "pos": holder.position, "title": title, "text": text, "hint": hint,
		"kind": kind, "requires": "", "once": once, "scare_msg": scare,
		"archive": archive, "taken": false, "node": holder, "base_y": pos.y
	})

func _build_items(room: Node3D) -> void:
	# 治疗室治疗车上的加药单：提示两条线索的位置
	_item(room, "treat_sheet", Vector3(-18.2, 0.9, 8.8), "paper", -0.3, "翻看治疗车上的加药单", "治疗室 · 夜间加药单",
		"加药单上写着：307 床，凌晨三点，地西泮一支。\n\n背面是护士的字迹：\n「307 的钥匙挂在护士站墙上，值班钥匙留在 307 的床头柜。夜里谁按铃都别去开，除了查房。」", "doc", true, "加药单背面，多出一行还没干的红字：『别回头。』")
	# 302 病房：查房记录，附一个惊吓点
	_item(room, "ward302_note", Vector3(-3.4, 0.57, -12.2), "paper", 0.25, "翻开 302 床尾的病历", "302 病房 · 查房记录",
		"查房栏里，302 两张床都写着「已出院」。日期是今天。\n\n可被褥还是温的，枕头上凹着两个人头的形状。\n\n【旧物档案 3/24：查房记录】", "doc", true, "多出来的童女，转过了头。", true)
	# 护士站：交班本、墙上钥匙板
	_item(room, "nurse_log", Vector3(0.95, 0.8, 9.05), "ledger", 0.12, "翻开护士交班本", "护士站 · 交班本",
		"22:40　307 床按铃，无人应答。钥匙还挂在墙上，谁也没去开。\n23:15　307 床又按铃。护士长说：别理它。\n00:00　307 床的铃，一直响到换班。\n\n交班本最后一页写着一行小字：「去 307 看看，钥匙在墙上。」\n\n附注：301 和污洗间的床铃都在响。复位后，请接通护士站墙上的总机。", "doc", false)
	_item(room, "ward_key", Vector3(4.6, 1.24, 4.87), "keyboard", 0.0, "取下钥匙板上的 307 钥匙", "307 病房钥匙",
		"钥匙牌上写着「307」。铜片被摸得发亮，像是被人反复取下来又挂回去。\n\n【获得：307 病房钥匙】可打开走廊北侧的 307 病房。", "key", false)
	# 307 病房：床头柜里的值班钥匙
	_item(room, "duty_key", Vector3(17.7, 0.7, -13.22), "key", 0.35, "拿起床头柜上的值班钥匙", "值班钥匙",
		"一枚细长的铁钥匙，拴着块旧铁牌：「后廊铁门」。\n钥匙下面压着半张被撕掉的照片，只剩一只穿护士鞋的脚。\n\n【获得：值班钥匙】可打开走廊东端的后廊铁门。", "key", false, "照片上那只护士鞋，不知何时，正对着你的脚。")

	# ---- 1.31 旧楼连廊与南侧三间新房：可选调查线，不参与 chapter_goal 主线链 ----
	_item(room, "wing_notice", Vector3(-14.4, 0.52, 17.95), "paper", 0.1, "读长凳上的封楼通知", "旧楼连廊 · 封楼通知",
		"「因管线检修，旧楼连廊自即日起夜间封闭。配液间、值班室、太平间一并停用，钥匙由值班护士保管。」\n\n落款是 1993 年 11 月，公章却盖在纸的背面。\n\n背面另有一行铅笔字：「封楼那天，值班表还没填完。」", "doc", true)
	_item(room, "supply_log", Vector3(-17.6, 0.92, 27.2), "ledger", 0.4, "翻看治疗车上的夜间配液记录", "配液间 · 夜间配液记录",
		"23:50　307 床，地西泮一支，配液人：值班护士。\n00:10　307 床，地西泮一支，配液人：值班护士。\n00:30　307 床，地西泮一支，配液人：值班护士。\n\n同一张单子上，交班本的 307 按铃时间是 22:40。药却一直配到后半夜。\n\n【旧物档案 8/24：夜间配液记录】", "doc", true,
		"配液记录最后一行的墨迹，正在慢慢往下淌。", true)
	_item(room, "roster_note", Vector3(-0.5, 0.86, 28.4), "ledger", 0.12, "翻开桌上没写完的夜班值班表", "值班室 · 夜班值班表",
		"床号　301　302　307\n交班　22:00　22:00　22:40\n签名　李　李　（空白）\n\n307 床的交班比别的床晚了四十分钟，签字栏却是空的。交班本上记着：22:40 307 按铃，无人应答；00:00 铃还在响。\n\n值班表右上角别着一把小铜钥匙，牌上写着「太平间」。\n\n【旧物档案 9/24：夜班值班表】", "doc", true, "", true)
	_item(room, "morgue_key", Vector3(1.4, 0.86, 28.4), "key", -0.2, "取下值班表上的太平间铜钥匙", "太平间铜钥匙",
		"一把小铜钥匙，拴着的铁牌磨得发白：「太平间 · 冷藏柜」。\n钥匙柄上缠着一小截红绳，和 307 门把上那圈是同一种。\n\n【获得：太平间钥匙】可打开旧楼连廊南侧的太平间。", "key", false)
	_item(room, "duty_card", Vector3(-5.2, 0.95, 32.6), "paper", 0.6, "查看柜子上的交接班卡片", "值班室 · 交接班卡片",
		"卡片正面：交班 22:40，接班 22:40，交接双方同一笔迹。\n卡片背面用红笔写着：「别在交班时间去 307，那时候床上没人，铃却会响。」\n\n压在卡片下面的是一只停摆的怀表，指针停在 00:00。\n\n【旧物档案 10/24：交接班卡片】", "doc", true,
		"怀表的秒针，忽然走了一格。", true)
	_item(room, "morgue_tag", Vector3(18.0, 0.62, 27.2), "paper", -0.3, "拾起担架上的脚趾牌", "太平间 · 无名脚趾牌",
		"一枚薄薄的铜牌，本该写姓名和床号，却只刻了一个「307」。\n背面有个用指甲划出来的字：「回」。\n\n冷柜第三格是空的，柜门从里面虚掩着，内壁结的霜上有一只手印。\n\n【旧物档案 11/24：无名脚趾牌】", "doc", true,
		"冷柜第三格的门，自己合上了。", true)

# 1.32 P2：房主种子下发的两条动态交叉线索（床号复核单 / 交班时间表）。
# 放在旧楼值班室与配液间已有桌面旁，不参与 chapter_goal 主线链。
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
	var spots: Array = [Vector3(-1.65, 0.86, 28.4), Vector3(-17.6, 0.92, 28.15)]
	for i in range(mini(2, clues.size())):
		var c: Dictionary = clues[i]
		_item(self, str(c.id), spots[i], "paper", 0.12, str(c.hint), str(c.title), str(c.text), "doc")
		var it: Dictionary = interactables[interactables.size() - 1]
		var taken: bool = bool(prev.get(str(c.id), false))
		it["taken"] = taken
		it["node"].visible = not taken

# 1.35 逐房间交互谜题：线索牌与选项牌摆在各房间空位，进度写 flags 随快照同步。
func _build_room_puzzles(room: Node3D) -> void:
	var clue_mat := B.m("rp_clue", Color("e3d3b0"), 0.92, 0.02, G.paper_tex())
	var opt_mat := B.m("rp_opt", Color("c9b48c"), 0.86, 0.08, G.chart_tex())
	for spec in puzzles.for_chapter(2):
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
			var candidate: Vector3 = player_pos + fd.rotated(Vector3.UP, offset) * 1.52
			candidate.y = 0
			if not is_blocked(candidate.x, candidate.z) and not is_blocked(candidate.x - 0.26, candidate.z) and not is_blocked(candidate.x + 0.26, candidate.z) and not is_blocked(candidate.x, candidate.z - 0.26) and not is_blocked(candidate.x, candidate.z + 0.26):
				p = candidate
				break
		scare_request = {"delay": 0.32, "pos": p, "msg": scare}
	if signal_prompt != null: signal_prompt.call(str(res["hint"]))

# ============================== 交互判定 ==============================

func _scan_furniture(n: Node, path: String) -> void:
	if n is MeshInstance3D and n.name.begins_with("struct_jamb"):
		solid_boxes.append(n.global_transform * n.mesh.get_aabb())
		return
	if n.has_meta("footprint"):
		var box: AABB = n.global_transform * n.get_meta("footprint")
		solid_boxes.append(box)
		if box.end.y > 1.18: occluders.append(box)
		return
	if path != "" and n is Node3D and not n.visible:
		return
	var p: String = path + "/" + n.name if path != "" else n.name
	if n is MeshInstance3D and n.mesh != null and not p.contains("/struct_"):
		var a: AABB = n.global_transform * n.mesh.get_aabb()
		if a.size.x < 20.0 and a.size.z < 20.0 and a.size.y > FURNITURE_MIN_H \
			and minf(a.size.x, a.size.z) > FURNITURE_MIN_XZ and a.position.y < 1.9:
			if a.end.y > 1.18: occluders.append(a)
			solid_boxes.append(AABB(Vector3(a.position.x, 0.0, a.position.z), Vector3(a.size.x, 1.0, a.size.z)))
	for c in n.get_children():
		_scan_furniture(c, p)

func _collect_solid_furniture() -> void:
	solid_boxes.clear()
	occluders.clear()
	_scan_furniture(self, "")
	cell_solids.clear()
	for b in solid_boxes:
		var lo := cell_of(b.position.x, b.position.z)
		var hi := cell_of(b.end.x, b.end.z)
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var cell := Vector2i(x, z)
				if not cell_solids.has(cell): cell_solids[cell] = []
				cell_solids[cell].append(b)

func _clear_path(eye: Vector3, target: Vector3, kind: String) -> bool:
	if equipment.inside(eye) or equipment.inside(target): return equipment.inside(eye) and equipment.inside(target)
	var distance := eye.distance_to(target)
	var count := ceili(distance / 0.075)
	for i in range(1, count):
		var point := eye.lerp(target, float(i) / count)
		var cell := cell_of(point.x, point.z)
		if cell.x < 0 or cell.y < 0 or cell.x >= COLS or cell.y >= ROWS or GRID[cell.y][cell.x] == "#":
			return false
		if kind != "door":
			for gate in doors.values():
				if gate.open or gate.cell != cell: continue
				if absf((point.x - gate.pos.x) if gate.axis == "v" else (point.z - gate.pos.z)) < 0.095:
					return false
	for box: AABB in occluders:
		if box.grow(0.052).has_point(target) or box.has_point(eye): continue
		if box.intersects_segment(eye, target) != null: return false
	return true

func _focus(pos: Vector3, look: Vector3, eye_height: float) -> Dictionary:
	if not staged.is_empty(): return {}
	var eye := pos + Vector3.UP * eye_height
	var direction := look.normalized()
	var flat := Vector2(look.x, look.z).normalized()
	var best: Dictionary = {}
	var score := INF
	for kind in ["item", "switch", "door"]:
		var targets: Array = interactables if kind == "item" else (switches if kind == "switch" else doors.values())
		for ref in targets:
			if kind == "item":
				if ref.taken or (ref.requires != "" and not flags.has(ref.requires)) or (ref.once and flags.has(ref.id)) or not _unlocked(ref):
					continue
				if ref.has("puzzle_id") and ref.node != null and not ref.node.visible:
					continue
			elif kind == "door" and (ref.open or ref.get("opening", false)):
				continue
			var offset: Vector3 = ref.pos - eye
			var horizontal := Vector2(offset.x, offset.z)
			var distance := horizontal.length()
			if distance >= (2.0 if kind == "switch" else (2.6 if kind == "door" else 2.4)): continue
			# 钥匙类小物件优先：放宽夹角/俯仰阈值并加权，避免被旁边的台面陈设抢走提示。
			var is_key: bool = kind == "item" and String(ref.get("kind", "")) == "key"
			var alignment := horizontal.normalized().dot(flat)
			if alignment < (0.42 if is_key else 0.57) and (distance > 0.42 or direction.y > -0.56): continue
			var d := offset.normalized().dot(direction)
			if d < (0.05 if is_key else 0.18): continue
			var rank: float = distance * 0.14 + (1.0 - alignment) * 0.6 + (1.0 - d)
			if is_key: rank -= 0.55
			if rank >= score or not _clear_path(eye, ref.pos, kind): continue
			var hint: String
			match kind:
				"item": hint = ref.hint
				"switch": hint = "开关：" + ("关灯" if lights_on else "开灯")
				"door":
					if ref["need"] == "": hint = "打开  ·  " + ref.name
					elif collected.has(ref.need): hint = "解锁  ·  " + ref.name
					else: hint = "已锁  ·  需要钥匙"
			score = rank
			best = {"type": kind, "ref": ref, "hint": hint}
	return best

func get_prompt(pos: Vector3, look: Vector3, eye_height := 1.66) -> String:
	var best := _focus(pos, look, eye_height)
	if best.is_empty():
		var a: Dictionary = anomalies.check(pos, look, eye_height)
		if not a.is_empty():
			aim_point = a["pos"]
			return str(a["hint"])
		return ""
	aim_point = best.ref.pos
	return best.hint

func interact(player_pos: Vector3, look_dir: Vector3, eye_height := 1.66) -> void:
	var best := _focus(player_pos, look_dir, eye_height)
	if best.is_empty():
		var a: Dictionary = anomalies.check(player_pos, look_dir, eye_height)
		if not a.is_empty():
			_report_anomaly(str(a["id"]))
		return
	if best.type == "switch":
		lights_on = not lights_on
		for l in room_lamps: _power(l, 1.0)
		for sw in switches: sw.node.get_meta("rocker").rotation.x = 0.27 if lights_on else -0.27
		audio.at("relay", best.ref.pos, 0.68)
		if signal_prompt != null: signal_prompt.call("开关：关灯" if lights_on else "开关：开灯")
		return
	var fd := Vector3(look_dir.x, 0, look_dir.z).normalized()
	if best["type"] == "item":
		var it = best["ref"]
		if it.has("puzzle_id"):
			_puzzle_act(it, player_pos, fd)
			return
		if it.kind == "unit": return
		if it.kind == "call":
			calls.press(it.call_index, flags)
			return
		flags[it["id"]] = true
		if it["kind"] == "key":
			collected.append(it["id"])
			audio.at("key", it["pos"])
		else:
			audio.at("paper", it["pos"], 0.93)
		if it["archive"]: archives += 1
		journal.append({"title": it["title"], "text": it["text"]})
		if it["node"] != null:
			it["node"].visible = false
			it["taken"] = true
		if it["scare_msg"] != "":
			var p: Vector3 = it["pos"]
			p.y = 0
			for offset in [0.0, 1.1, -1.1, 2.2, -2.2, PI]:
				var candidate: Vector3 = player_pos + fd.rotated(Vector3.UP, offset) * 1.52
				candidate.y = 0
				if not is_blocked(candidate.x, candidate.z) and not is_blocked(candidate.x - 0.26, candidate.z) and not is_blocked(candidate.x + 0.26, candidate.z) and not is_blocked(candidate.x, candidate.z - 0.26) and not is_blocked(candidate.x, candidate.z + 0.26):
					p = candidate
					break
			scare_request = {"delay": 0.32, "pos": p, "msg": it["scare_msg"]}
		if signal_doc != null: signal_doc.call(it["title"], it["text"])
		_after_progress(str(it["id"]))
		return
	var d = best["ref"]
	if d["need"] != "" and not collected.has(d["need"]):
		audio.at("lock", d.pos, 0.84, 550)
		if signal_doc != null: signal_doc.call(d["name"] + " · 锁着", d["locked"])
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
	audio.at("door", d.pos, 1.0, 600)
	if d["need"] != "" and signal_doc != null:
		signal_doc.call(d["name"] + " · 已开启", d["open_text"])
	_after_progress(str(d["id"]))
	if d["clear"] and signal_clear != null:
		signal_clear.call()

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

func export_state()->Dictionary:
	var doors_open:Dictionary={}
	for id in doors:
		doors_open[id]=bool(doors[id].get("open",false))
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
		"doors_open":doors_open,
		"taken":taken,
		"lights_on":lights_on,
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
	var dd=d.get("doors_open",{})
	if dd is Dictionary:
		for id in doors:
			var op:bool=bool(dd.get(id,false))
			doors[id]["open"]=op
			if doors[id].has("opening"): doors[id]["opening"]=false
			if doors[id].get("leaf",null)!=null:
				var lf:MeshInstance3D=doors[id]["leaf"]
				var old=lf.get_meta("swing") if lf.has_meta("swing") else null
				if old!=null and old.is_valid():old.kill()
				lf.visible=not op
				lf.rotation.y=float(doors[id].get("leaf_rot",lf.rotation.y))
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
	staged = {}
	scare_request = {}
	audio.stop_actions()
	for sw in switches: sw.node.get_meta("rocker").rotation.x = 0.27
	flags.clear(); collected.clear(); journal.clear(); archives = 0
	lights_on = true
	for it in interactables:
		it["taken"] = false
		if it["node"] != null: it["node"].visible = true
	for d in doors.values():
		d["open"] = false
		if d.has("leaf") and d["leaf"]!=null:
			var lf:MeshInstance3D=d["leaf"]
			var old=lf.get_meta("swing") if lf.has_meta("swing") else null
			if old!=null and old.is_valid():old.kill()
			lf.visible=true
			lf.rotation.y=float(d.get("leaf_rot",lf.rotation.y))
	_reset_lamp_fx()
	if scare_entity != null: scare_entity.visible = false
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
	var camera := get_viewport().get_camera_3d()
	_tick_12(delta, camera)
	if not scare_request.is_empty():
		scare_request.delay -= delta
		if scare_request.delay <= 0:
			_trigger_scare(scare_request.pos, scare_request.msg)
			scare_request = {}
	var t := float(Time.get_ticks_msec()) * 0.001
	for i in lanterns.size():
		lanterns[i].rotation.z = sin(t * 1.2 + float(i) * 2.0) * 0.055
	for i in dolls.size():
		dolls[i].rotation.z = sin(t * 0.85 + float(i) * 1.7) * 0.018
	if scare_entity != null and scare_entity.visible:
		scare_entity.rotation.z = sin(t * 23.0) * 0.028
	if lights_on:
		for l in flicker_lamps:
			var phase := fposmod(t + l.position.x * 0.53, 17.0)
			_power(l, 0.13 if phase < 0.23 else 0.98 + 0.02 * sin(t * 1.3))
	if scare_timer > 0.0:
		scare_timer -= horror.shock_step(delta, camera, self, scare_entity)
		if scare_timer <= 0.0 and scare_entity != null:
			scare_entity.visible = false

func _dynamic_roots(room:Node3D)->Array:
	var ex:Array=[]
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
	if horror.root!=null:ex.append(horror.root)
	if anomalies.root!=null:ex.append(anomalies.root)
	return ex

func _phone_lod(room: Node3D, progress:=Callable()) -> void:
	if progress.is_valid():await progress.call(90,"优化手机画面")
	B.merge_static(room,_dynamic_roots(room))
	if progress.is_valid():await progress.call(91,"检查可视距离")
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
