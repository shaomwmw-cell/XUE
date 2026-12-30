extends RefCounted
class_name ScarePool

# 1.33 · 随机恐怖事件池（提案：逐步扩至 80~120 个事件）+ 渐进环境变化。
#
# 96 条参数化事件 = 4 类表现 × 24 个变体。房主开局按本局种子洗牌出顺序，
# 只把 variant id 追加到既有 shift_haunt 数据里；各端用 spec(id) 纯查表得到
# 同样的持续时间、音效、字幕、落点偏好与环境变化，因此重连/迟到加入一致。
#
# 每条 [ttl, cue, text, fx, dist, flicker]：
#   ttl      秒，落在提案建议的持续时间区间内
#   cue      audio_gen 已注册的 sc_* / extra_* 音效名
#   text     个人字幕（可空），只给目标玩家，不污染共享实体
#   fx       落点处的环境变化，全部复用 horror_fx / world 现有接口
#   dist     落点距离偏好（choose 的候选距离序列按此重排）
#   flicker  灯闪时长（0 表示不闪）
# stage 由变体序号派生：0~7 = 铺垫，8~17 = 加剧，18~23 = 实体变化。
# make() 按 stage 分桶洗牌后串接，保证「紧张—缓和—怀疑—再惊吓」的渐进节奏。

const KINDS := ["echo", "shadow", "blackout", "double"]

const FX_NONE := "none"
const FX_FLICKER := "flicker"
const FX_DROP := "drop"
const FX_PAPERS := "papers"
const FX_WHEELCHAIR := "wheelchair"
const FX_APPARITION := "apparition"
const FX_STINGER := "stinger"
const FX_STEPS := "steps"
const FX_HUM := "hum"

# 身后跟随 / 个人幻觉：3~9 秒，多为声音与个人字幕，不生成共享实体。
const ECHO := [
	[3.2, "sc_step_slow", "身后多了一串脚步，比你的慢半拍。", FX_STEPS, 2.5, 0.0],
	[4.0, "sc_whisper1", "「别回头，还没到第三次。」", FX_NONE, 4.5, 0.0],
	[5.0, "sc_breath", "耳朵后面的呼吸，和你的节奏错开一拍。", FX_NONE, 2.5, 0.0],
	[3.6, "sc_scrape", "墙里有人用指甲刮着什么，一路跟着你。", FX_FLICKER, 4.5, 0.8],
	[6.0, "sc_murmur", "广播里在念号，念的是你的工号。", FX_NONE, 6.5, 0.0],
	[4.4, "sc_vhs", "旧电视自己亮了，雪花里印着一行病历号。", FX_FLICKER, 6.5, 1.2],
	[7.0, "sc_drip", "输液管的滴答声，从空病房里传出来。", FX_HUM, 4.5, 0.0],
	[5.4, "sc_radio", "收音机调到一个不存在的频段，有人在报床号。", FX_NONE, 6.5, 0.0],
	[6.2, "sc_whisper2", "「这张床，刚才还是空的。」", FX_DROP, 4.5, 0.0],
	[8.0, "sc_step_slow", "脚步绕到你左侧，停住了。", FX_FLICKER, 2.5, 1.6],
	[5.8, "sc_crt", "监控画面闪了一下，多出一行时间戳。", FX_FLICKER, 6.5, 1.9],
	[7.4, "sc_static", "耳机里全是噪点，噪点里有人数数。", FX_STEPS, 4.5, 0.0],
	[4.8, "sc_numbers", "叫号屏跳出 03:00，然后是你的名字。", FX_PAPERS, 6.5, 0.0],
	[6.6, "sc_whisper1", "「你把灯关了，他们才敢走。」", FX_HUM, 2.5, 0.0],
	[8.6, "sc_breath", "第三次回头，什么都没有；呼吸却更近了。", FX_STINGER, 2.5, 0.0],
	[5.2, "sc_impact", "某间病房里，有什么重重落在地上。", FX_DROP, 6.5, 0.0],
	[7.8, "sc_slam", "远处一扇门被关上，接着又是一扇。", FX_FLICKER, 4.5, 2.1],
	[6.8, "sc_whoosh", "走廊尽头的帘子被掀开，没有人经过。", FX_APPARITION, 6.5, 0.0],
	[9.0, "sc_murmur", "空床位上传来翻身的声音，床单还是平的。", FX_WHEELCHAIR, 4.5, 0.0],
	[8.2, "sc_static", "灯管在响，响声拼成一句「快走」。", FX_FLICKER, 2.5, 2.4],
	[7.2, "sc_whisper2", "「你数过今晚一共有几个人吗？」", FX_APPARITION, 6.5, 0.0],
	[8.8, "sc_radio", "失真的求救声从每一个喇叭里同时响起。", FX_STINGER, 4.5, 0.0],
	[6.4, "sc_drip", "地上的水渍一路延伸到你脚边，还在变长。", FX_PAPERS, 2.5, 0.0],
	[9.0, "sc_step_slow", "脚步停在你背后一米，再也不动了。", FX_HUM, 2.5, 0.0],
]

# 远处人影 / 走廊横穿：4.5~10 秒，共享鬼影 + 视线检测。
const SHADOW := [
	[5.0, "sc_step_slow", "", FX_NONE, 6.5, 0.0],
	[6.0, "sc_whisper1", "走廊尽头站着一个人，看不清脸。", FX_FLICKER, 6.5, 1.0],
	[4.5, "sc_whoosh", "有东西从门缝前横穿过去。", FX_NONE, 4.5, 0.0],
	[7.0, "sc_breath", "", FX_FLICKER, 6.5, 1.4],
	[5.6, "sc_scrape", "门缝里露出一截袖口，一直没动。", FX_NONE, 2.5, 0.0],
	[8.0, "sc_murmur", "那个人影穿着本院的制服。", FX_FLICKER, 6.5, 1.8],
	[6.4, "sc_crt", "监控里的人比走廊里多一个。", FX_APPARITION, 4.5, 0.0],
	[9.0, "sc_whisper2", "", FX_FLICKER, 6.5, 2.0],
	[5.2, "sc_static", "灯暗了半秒，人影近了两米。", FX_DROP, 4.5, 0.0],
	[7.6, "sc_impact", "轮椅自己从人影身后滑了出来。", FX_WHEELCHAIR, 6.5, 0.0],
	[6.8, "sc_drip", "地上多了一串湿脚印，通向那个人。", FX_PAPERS, 4.5, 0.0],
	[8.4, "sc_slam", "所有病房的门同时开了一条缝。", FX_APPARITION, 6.5, 0.0],
	[5.8, "sc_fluorescent", "灯管一闪，人影换了个姿势。", FX_FLICKER, 2.5, 2.2],
	[9.4, "sc_radio", "广播叫了那个人的名字，是你的。", FX_STINGER, 6.5, 0.0],
	[7.2, "sc_vhs", "旧电视里的画面，正好是这条走廊。", FX_FLICKER, 4.5, 2.4],
	[6.2, "sc_numbers", "叫号屏多出一位，没人按过铃。", FX_APPARITION, 6.5, 0.0],
	[8.8, "sc_whisper1", "「他一直站在这儿，从交接班开始。」", FX_WHEELCHAIR, 4.5, 0.0],
	[5.4, "sc_stinger2", "照片上的人少了一张脸。", FX_DROP, 2.5, 0.0],
	[9.8, "sc_hum", "走廊尽头的灯全灭了，只剩他还亮着轮廓。", FX_FLICKER, 6.5, 2.5],
	[7.4, "sc_step_slow", "人影慢慢转过来，动作比你转身慢。", FX_APPARITION, 4.5, 0.0],
	[6.6, "sc_static", "病历车上摊开的病历，写着今夜。", FX_PAPERS, 6.5, 0.0],
	[10.0, "sc_murmur", "所有空床的被子，同时隆起了一点。", FX_WHEELCHAIR, 6.5, 0.0],
	[8.0, "sc_slam", "镜子里的自己，晚了一秒才抬头。", FX_STINGER, 2.5, 0.0],
	[9.2, "sc_breath", "人影不见了，地上留着一双鞋。", FX_DROP, 4.5, 0.0],
]

# 区域停电 / 灯闪：4.6~9 秒，与 12 秒合闸窗口、追逐互斥。
const BLACKOUT := [
	[4.6, "sc_fluorescent", "灯管全灭了。", FX_NONE, 6.5, 1.2],
	[5.4, "sc_crt", "应急灯亮起，走廊比刚才短了一截。", FX_FLICKER, 6.5, 1.6],
	[6.2, "sc_hum", "", FX_NONE, 4.5, 0.0],
	[5.0, "sc_static", "配电箱里有人轻轻合上了一路闸。", FX_DROP, 6.5, 0.0],
	[7.0, "sc_step_slow", "黑暗里的脚步，从配电室方向来。", FX_STEPS, 4.5, 0.0],
	[6.6, "sc_vhs", "监控画面变成雪花，最后一帧多了个人。", FX_APPARITION, 6.5, 0.0],
	[5.8, "sc_whisper1", "「别去合闸，他就站在闸后面。」", FX_FLICKER, 4.5, 2.0],
	[8.0, "sc_slam", "整层楼的门在黑暗里依次关上。", FX_STINGER, 6.5, 0.0],
	[6.0, "sc_drip", "停电后，输液泵还在滴。", FX_PAPERS, 4.5, 0.0],
	[7.4, "sc_radio", "备用电源启动，广播里是一段倒放的交班录音。", FX_HUM, 6.5, 0.0],
	[5.2, "sc_impact", "黑暗中有什么从桌上滚下来。", FX_DROP, 2.5, 0.0],
	[8.4, "sc_murmur", "灯亮了一瞬，走廊尽头多了一排人。", FX_APPARITION, 6.5, 0.0],
	[6.8, "sc_breath", "", FX_FLICKER, 4.5, 2.3],
	[7.8, "sc_numbers", "叫号屏在停电时亮着，号码停在 03:00。", FX_WHEELCHAIR, 6.5, 0.0],
	[5.6, "sc_scrape", "墙里传来拉闸的声音，一次，又一次。", FX_FLICKER, 2.5, 2.5],
	[8.8, "sc_whoosh", "帘子在无风的黑暗里全部荡开。", FX_APPARITION, 4.5, 0.0],
	[6.4, "sc_stinger3", "恢复供电时，灯下多了一摊水。", FX_PAPERS, 6.5, 0.0],
	[9.0, "sc_whisper2", "「刚才那段时间，不算在交班里。」", FX_STINGER, 4.5, 0.0],
	[7.2, "sc_static", "每一盏灯都亮了，只有你头顶那盏没亮。", FX_FLICKER, 6.5, 2.4],
	[8.2, "sc_impact", "轮椅从黑暗里滑出来，停在你脚边。", FX_WHEELCHAIR, 2.5, 0.0],
	[5.0, "sc_crt", "监控里的时间比墙上的钟快了三分钟。", FX_DROP, 6.5, 0.0],
	[9.0, "sc_hum", "灯全灭了，可所有病历都翻到了最后一页。", FX_APPARITION, 6.5, 0.0],
	[6.6, "sc_slam", "配电室的门自己关上，里面有人在数数。", FX_STEPS, 4.5, 0.0],
	[8.6, "sc_vhs", "复电后的第一帧，照片里的人全换了一遍。", FX_STINGER, 6.5, 0.0],
]

# 假队友 / 替身：10~14 秒，共享实体，与停电/追逐互斥。
const DOUBLE := [
	[10.0, "sc_step_slow", "走廊里多了第五个人。", FX_NONE, 6.5, 0.0],
	[11.0, "sc_whisper1", "他穿着某个队友的衣服，没有姓名牌。", FX_FLICKER, 6.5, 1.0],
	[12.0, "sc_breath", "", FX_NONE, 6.5, 0.0],
	[10.6, "sc_scrape", "他的脚步没有声音。", FX_STEPS, 4.5, 0.0],
	[13.0, "sc_murmur", "手电照到他时，他停住了。", FX_FLICKER, 6.5, 1.6],
	[11.4, "sc_crt", "监控里数不出第五个人。", FX_APPARITION, 6.5, 0.0],
	[12.4, "sc_static", "他跟着队伍走，却没进过任何一扇门。", FX_DROP, 4.5, 0.0],
	[10.2, "sc_vhs", "旧电视里正在播他走过的走廊。", FX_FLICKER, 6.5, 2.0],
	[13.4, "sc_whisper2", "「别让他看见你在看他。」", FX_STINGER, 6.5, 0.0],
	[11.8, "sc_radio", "对讲机里多了一个人的呼吸，没有呼号。", FX_HUM, 4.5, 0.0],
	[12.8, "sc_impact", "他碰倒的托盘，落地声慢了半秒。", FX_DROP, 6.5, 0.0],
	[10.8, "sc_numbers", "叫号屏上的人数，比在场的多一位。", FX_PAPERS, 6.5, 0.0],
	[13.8, "sc_slam", "他身后的门全部自己关上了。", FX_WHEELCHAIR, 4.5, 0.0],
	[11.2, "sc_drip", "他站过的地方，留下一小摊药水。", FX_FLICKER, 6.5, 2.2],
	[12.2, "sc_whoosh", "灯一暗，他就近了一截。", FX_APPARITION, 6.5, 0.0],
	[10.4, "sc_stinger1", "他忽然转头，动作和你完全不同步。", FX_STINGER, 2.5, 0.0],
	[13.6, "sc_murmur", "值班表上多了一个签退的名字，墨迹未干。", FX_PAPERS, 6.5, 0.0],
	[11.6, "sc_step_slow", "他停在门口，等所有人先进去。", FX_FLICKER, 4.5, 2.4],
	[12.6, "sc_whisper1", "「他说他是来接班的。」", FX_DROP, 6.5, 0.0],
	[14.0, "sc_hum", "整条走廊只剩他的手电亮着。", FX_WHEELCHAIR, 6.5, 0.0],
	[10.0, "sc_static", "所有照片里的合影，都多出一个位置。", FX_APPARITION, 6.5, 0.0],
	[13.2, "sc_breath", "他凑到耳边，呼出的气是凉的。", FX_STINGER, 2.5, 0.0],
	[11.0, "sc_scrape", "柜门自己开了一条缝，里面是他的工牌。", FX_DROP, 4.5, 0.0],
	[14.0, "sc_fluorescent", "灯亮起来时，他站在队伍最末尾。", FX_FLICKER, 6.5, 2.5],
]

const TABLES := {"echo": ECHO, "shadow": SHADOW, "blackout": BLACKOUT, "double": DOUBLE}

# 旧 1.32 池里的 4 个裸事件名，作为未知 id 的兜底，保证老存档/测试桩仍可用。
const DEFAULT_TTL := {"shadow": 9.0, "blackout": 4.6, "echo": 5.0, "double": 12.0}


static func _stage_of(variant: int) -> int:
	return 0 if variant < 8 else (1 if variant < 18 else 2)


static func spec(id: String) -> Dictionary:
	# 纯查表：同 id 在任何端、任何时刻返回同一份参数。
	for kind in KINDS:
		var table: Array = TABLES[kind]
		for i in table.size():
			if id == "%s_%02d" % [kind, i + 1]:
				var row: Array = table[i]
				return {
					"id": id, "kind": kind, "ttl": float(row[0]), "cue": str(row[1]),
					"text": str(row[2]), "fx": str(row[3]), "dist": float(row[4]),
					"flicker": float(row[5]), "stage": _stage_of(i),
				}
	if KINDS.has(id):
		return {"id": id, "kind": id, "ttl": float(DEFAULT_TTL.get(id, 8.0)),
			"cue": "sc_whisper1", "text": "", "fx": FX_NONE, "dist": 6.5,
			"flicker": 0.0, "stage": 0}
	return {}


static func kind_of(id: String) -> String:
	var s := spec(id)
	return str(s.get("kind", id)) if not s.is_empty() else id


static func ids() -> Array:
	var out: Array = []
	for kind in KINDS:
		var table: Array = TABLES[kind]
		for i in table.size(): out.append("%s_%02d" % [kind, i + 1])
	return out


static func _shuffled(arr: Array, rng: RandomNumberGenerator) -> Array:
	var out: Array = arr.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func make(seed: int, ch: int) -> Array:
	# 96 项按 stage 分桶各自洗牌再串接：种子决定顺序，阶段决定节奏。
	# 因此同种子可复现、不同种子有变化，且任何一局都是「铺垫 → 加剧 → 实体变化」。
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed) + int(ch) * 104729
	var buckets: Array = [[], [], []]
	for kind in KINDS:
		var table: Array = TABLES[kind]
		for i in table.size():
			buckets[_stage_of(i)].append("%s_%02d" % [kind, i + 1])
	var out: Array = []
	for b in buckets: out.append_array(_shuffled(b, rng))
	return out


static func stage_of(index: int) -> int:
	# 池位置对应的阶段边界：铺垫 32 项、加剧 40 项、实体变化 24 项。
	return 0 if index < 32 else (1 if index < 72 else 2)


static func stage_by_count(count: int) -> int:
	# 已播事件数推进的渐进阶段，与池顺序一致（供调度层做额外环境痕迹）。
	return 0 if count < 12 else (1 if count < 36 else 2)
