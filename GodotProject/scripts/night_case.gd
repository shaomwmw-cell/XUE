extends RefCounted
class_name NightCase

# 1.32 · P2：本局谜案。
# 房主在开局时抽一个种子，通过 shift_state 快照与自动存档下发；各端用同一个
# make(seed, chapter) 纯函数派生答案、线索文本、监控破绽和事件池顺序。
# 因此答案是「房主权威 + 可复现」，重连、迟到加入和续玩都不会变。
#
# 可解性：门诊楼「挂号底联」给出封条前两位、「药袋编号」给出封条末位；
# 住院楼「床号复核单」给出前两位、「交班时间表」给出末位。
# 两处线索可顺序查找，多人可分头核对，监控两路镜头只作交叉验证。

const EVENT_TYPES := ["echo", "shadow", "blackout", "double"]
const ScarePool = preload("res://scripts/scare_pool.gd")

const REG_LEADS := [
	"收费处留存联压在玻璃板下，当日第 %02d 号挂号的底联没有撕走。红章盖在「复核」栏，笔迹和你的工牌一样。\n\n背面用铅笔补了一行：「封条前两位，按挂号号抄。」",
	"挂号簿被水泡过的那一页摊在柜台上，最后一行是第 %02d 号。名字栏写着周明远，日期却是明天凌晨三点。\n\n页脚的印章说明：「封存柜封条前两位 = 当日挂号号」。",
	"取号机吐出一张没撕的号条：第 %02d 号，02:59。下一张本该是加一位，可机器里卡着的仍旧是同一张。\n\n号条背面印着：「封条前两位照抄号序」。",
]

const BAG_LEADS := [
	"药房退回的药袋堆在桌角，最上面一只印着「%03d-%d」。袋口封得严严实实，里面却空得发响。\n\n发药单备注：「封条末位 = 药袋编号的校验位」。",
	"处置室托盘里躺着一只没拆封的药袋，编号 %03d-%d。签收栏空着，领药人一栏却已经签了你的名字。\n\n袋侧写着：「末位即校验位，别按袋号猜」。",
	"走廊尽头滚来一只药袋，编号 %03d-%d。袋底沾着长明灯油，标签上的日期是 1993 年 7 月 15 日。\n\n护士在标签角上补了一句：「封条末位看校验位」。",
]

const BED_LEADS := [
	"值班室抽屉里的床号复核单写着：今夜唯一空床是 %02d 床。可交班本上，这床从昨天起就标着「封存勿动」。\n\n单子抬头印着：「封条前两位 = 空床床号」。",
	"配液间的床号牌被翻了过来，背面用红笔写着 %02d 床。护士站的床位表上，这个号码被划掉了三次。\n\n牌套里夹着字条：「封条前两位按空床号」。",
	"太平间门口挂着一块床号复核牌：%02d 床，无姓名，无脚趾牌。牌子边缘还是新的。\n\n背面刻着一行小字：「前两位照床号抄」。",
]

const SHIFT_LEADS := [
	"交班时间表贴在值班室墙上，最后一次交班写着 03:0%d。可墙上的钟停在 03:00，签退栏已经有你的笔迹。\n\n表下注明：「封条末位 = 交班分钟」。",
	"值班表背面记着一次不存在的交班：03:0%d，交接人一栏两个名字叠在一起，都是你。\n\n旁批：「末位取交班分钟，别用床号」。",
	"旧楼连廊的挂钟被人拨到 03:0%d，玻璃下压着半张交班时间条，收件人写着「本人」。\n\n条尾印着：「封条末位即分钟数」。",
]


static func _shuffled(arr: Array, rng: RandomNumberGenerator) -> Array:
	var out: Array = arr.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func _pool(seed: int, ch: int) -> Array:
	# 1.33：96 条参数化事件池，按阶段分桶洗牌（铺垫 → 加剧 → 实体变化）。
	# 顺序仍由种子决定，连续三局必有变化且可复现，各端用 spec(id) 查同一份参数。
	return ScarePool.make(seed, ch)


static func make(seed: int, ch: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed) + int(ch) * 7919
	var pair: int = rng.randi_range(12, 96)
	var last: int = rng.randi_range(1, 9)
	var reg: String = REG_LEADS[rng.randi_range(0, REG_LEADS.size() - 1)] if ch == 0 else BED_LEADS[rng.randi_range(0, BED_LEADS.size() - 1)]
	var bag: String = BAG_LEADS[rng.randi_range(0, BAG_LEADS.size() - 1)] if ch == 0 else SHIFT_LEADS[rng.randi_range(0, SHIFT_LEADS.size() - 1)]
	var serial: int = rng.randi_range(100, 899)
	var code: String = "%02d%d" % [pair, last]
	var first_text: String = reg % pair
	var second_text: String = bag % [serial, last] if ch == 0 else bag % last
	var glitch: int = rng.randi_range(1, 2)
	var pool: Array = _pool(int(seed), int(ch))
	var first_id: String = "case_register" if ch == 0 else "case_bed"
	var second_id: String = "case_bag" if ch == 0 else "case_handover"
	return {
		"seed": int(seed), "ch": int(ch), "code": code,
		"pair": pair, "last": last, "serial": serial,
		"first_text": first_text, "second_text": second_text,
		"glitch": glitch, "pool": pool,
		"clues": [
			{"id": first_id, "title": "挂号底联 · 封条前两位" if ch == 0 else "床号复核单 · 封条前两位",
			 "text": first_text, "hint": "核对挂号底联" if ch == 0 else "核对床号复核单"},
			{"id": second_id, "title": "药袋编号 · 封条末位" if ch == 0 else "交班时间表 · 封条末位",
			 "text": second_text, "hint": "核对药袋编号" if ch == 0 else "核对交班时间表"},
		],
	}


static func clue_ids(ch: int) -> Array:
	return ["case_register", "case_bag"] if ch == 0 else ["case_bed", "case_handover"]


static func new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483646)
