extends RefCounted
class_name RoomPuzzles

# 1.35 · 逐房间扩建与交互谜题（门诊 8 房 / 住院 9 房）。
# 纯逻辑模块：不持有 Node、不读父节点，只通过传入的 flags / journal 记账。
# 进度全部写进世界 flags（rp_<id>_step / rp_<id>_solved / rp_<id>_clue），
# 因此随既有 export_state / import_state / state_seq 快照自动同步与存档，不扩容联机协议。
# 每个谜题的线索牌与全部选项都在同一房间、无时间窗、不依赖队友或主线钥匙，保证单人可完整解开。

const PREFIX := "rp_"

const DEFS: Array[Dictionary] = [
	# ==================== 门诊楼：8 房 ====================
	{
		"id": "c1_reg_records", "chapter": 1, "room": "挂号处", "prop": "挂号底联",
		"c": 2.5, "r": 2.3,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.98},
		"clue_title": "挂号处 · 底联查档须知",
		"clue_text": "「失踪患者底联按日期归档：先翻被撕去的那页（7 月 14 日），再翻次日退号的那页（7 月 15 日），最后翻重新挂号的那页（7 月 16 日）。」\n\n压在须知下的便签：打印机今晚一直在空转，纸盒里却多了一张写着你名字的号票。",
		"clue_hint": "阅读挂号处查档须知",
		"options": [
			{"id": "0714", "label": "07月14日", "dc": -0.22, "dr": 0.0, "y": 0.98},
			{"id": "0715", "label": "07月15日", "dc": 0.0, "dr": 0.0, "y": 0.98},
			{"id": "0716", "label": "07月16日", "dc": 0.22, "dr": 0.0, "y": 0.98},
		],
		"solution": ["0714", "0715", "0716"],
		"hint": "翻查挂号底联",
		"reward_title": "挂号处 · 失踪患者档案",
		"reward_text": "三张底联拼在一起，姓名栏都是「周明远」。14 日挂号、15 日退号、16 日又挂了同一个号，窗口经办人一栏却全是同一枚工号章。\n\n打印机忽然自己响起来，吐出一张还没写日期的号票，上面是你的名字。\n\n【门诊房间谜题 1/8 · 单人可解】",
		"scare": "打印机吐出的号票上，姓名墨迹还是湿的。",
		"archive": true,
	},
	{
		"id": "c1_waiting_queue", "chapter": 1, "room": "候诊区", "prop": "叫号条",
		"c": 3.0, "r": 6.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.92},
		"clue_title": "候诊区 · 叫号顺序条",
		"clue_text": "叫号屏黑着，只剩三张滚出来的纸条：「02:58 306 号」「02:59 308 号」「03:00 307 号」。\n\n按时间先后把三张条插回读卡槽，就能调出当晚真正的叫号记录。",
		"clue_hint": "查看叫号顺序条",
		"options": [
			{"id": "306", "label": "02:58 · 306", "dc": -0.22, "dr": 0.0, "y": 0.92},
			{"id": "307", "label": "03:00 · 307", "dc": 0.0, "dr": 0.0, "y": 0.92},
			{"id": "308", "label": "02:59 · 308", "dc": 0.22, "dr": 0.0, "y": 0.92},
		],
		"solution": ["306", "308", "307"],
		"hint": "插回叫号条",
		"reward_title": "候诊大厅 · 叫号回放",
		"reward_text": "读卡槽亮起：306 号应诊、308 号应诊、307 号叫了三次无人应答。第三条记录后面多出一行广播稿：「请陪同人员先行离开。」\n\n候诊大厅的广播突然开了，用你同事的声音叫出你的工号。\n\n【门诊房间谜题 2/8 · 单人可解】",
		"scare": "广播里，正在呼叫你的名字。",
		"archive": true,
	},
	{
		"id": "c1_cashier_invoice", "chapter": 1, "room": "收费处", "prop": "旧发票",
		"c": 16.4, "r": 2.3,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 1.02},
		"clue_title": "收费处 · 票据柜便签",
		"clue_text": "「复核台下保险柜的密码，是 1993 年 7 月 14 日那张作废发票的流水号前三位：4、7、2。别用今天的日期。」",
		"clue_hint": "读票据柜便签",
		"options": [
			{"id": "4", "label": "数字 4", "dc": -0.22, "dr": 0.0, "y": 1.02},
			{"id": "7", "label": "数字 7", "dc": 0.0, "dr": 0.0, "y": 1.02},
			{"id": "2", "label": "数字 2", "dc": 0.22, "dr": 0.0, "y": 1.02},
		],
		"solution": ["4", "7", "2"],
		"hint": "拨动保险柜密码轮",
		"reward_title": "收费处 · 作废发票",
		"reward_text": "保险柜里只有一张盖了红章的作废发票：缴费人「周明远」，项目「夜班陪护，一人」，金额栏却写着「两名」。\n\n你抬头看收费窗口，玻璃后那把空椅子往后挪了半寸。\n\n【门诊房间谜题 3/8 · 单人可解】",
		"scare": "收费窗口的玻璃后，收银员慢慢抬起了头。",
		"archive": true,
	},
	{
		"id": "c1_injection_bottles", "chapter": 1, "room": "处置室", "prop": "输液瓶架",
		"c": 17.0, "r": 7.6,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.94},
		"clue_title": "注射室 · 输液核对卡",
		"clue_text": "「三瓶输液按浓度由低到高挂：生理盐水（A）→ 葡萄糖（B）→ 甘露醇（C）。顺序错了会报警。」\n\n卡背用指甲划着：别看第四瓶，架子只有三格。",
		"clue_hint": "读输液核对卡",
		"options": [
			{"id": "A", "label": "A · 生理盐水", "dc": -0.22, "dr": 0.0, "y": 0.94},
			{"id": "B", "label": "B · 葡萄糖", "dc": 0.0, "dr": 0.0, "y": 0.94},
			{"id": "C", "label": "C · 甘露醇", "dc": 0.22, "dr": 0.0, "y": 0.94},
		],
		"solution": ["A", "B", "C"],
		"hint": "挂上输液瓶",
		"reward_title": "注射室 · 第四瓶",
		"reward_text": "三瓶归位，输液架却轻轻一沉，像挂上了第四瓶。\n\n瓶签上写着你的床号。旁边那把空椅子，自己转了过来。\n\n【门诊房间谜题 4/8 · 单人可解】",
		"scare": "空椅子缓缓转过来，对着你。",
		"archive": true,
	},
	{
		"id": "c1_mirror_text", "chapter": 1, "room": "门诊大厅", "prop": "镜面字牌",
		"c": 13.0, "r": 5.6,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 1.24},
		"clue_title": "洗漱间 · 镜面刻字",
		"clue_text": "镜子上用口红反写着三个字，正着念是「日、月、回」。\n\n旁边一行小字：「镜中的话要倒着念，才会显出真正的意思。」",
		"clue_hint": "辨认镜面刻字",
		"options": [
			{"id": "日", "label": "镜字 · 日", "dc": -0.22, "dr": 0.0, "y": 1.24},
			{"id": "月", "label": "镜字 · 月", "dc": 0.0, "dr": 0.0, "y": 1.24},
			{"id": "回", "label": "镜字 · 回", "dc": 0.22, "dr": 0.0, "y": 1.24},
		],
		"solution": ["回", "月", "日"],
		"hint": "按镜中倒序点字",
		"reward_title": "洗漱间 · 倒影",
		"reward_text": "倒序念完，镜面浮出一行新字：「别回头，他比你慢半拍。」\n\n你抬手抹掉雾气，镜子里的手却停在原处，过了两秒才跟着动。\n\n【门诊房间谜题 5/8 · 单人可解】",
		"scare": "镜子里的自己，慢了半拍才抬手。",
		"archive": true,
	},
	{
		"id": "c1_duty_monitor", "chapter": 1, "room": "值班室", "prop": "监控检修盘",
		"c": 17.0, "r": 12.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 1.05},
		"clue_title": "值班室 · 监控检修单",
		"clue_text": "「监控雪花三步骤：先换保险丝，再接信号线，最后擦镜头。一步都不能跳。」\n\n检修单末尾：修好后别数画面里的人。",
		"clue_hint": "读监控检修单",
		"options": [
			{"id": "fuse", "label": "换保险丝", "dc": -0.22, "dr": 0.0, "y": 1.05},
			{"id": "wire", "label": "接信号线", "dc": 0.0, "dr": 0.0, "y": 1.05},
			{"id": "lens", "label": "擦镜头", "dc": 0.22, "dr": 0.0, "y": 1.05},
		],
		"solution": ["fuse", "wire", "lens"],
		"hint": "检修监控设备",
		"reward_title": "值班室 · 多路监控",
		"reward_text": "画面清楚了：走廊三台摄像头，四个走动的人影。你数了三遍，还是四个。\n\n第四个人始终背对着镜头，胸牌位置一片空白。\n\n【门诊房间谜题 6/8 · 单人可解】",
		"scare": "监控画面里，多出一个人影。",
		"archive": true,
	},
	{
		"id": "c1_power_fuse", "chapter": 1, "room": "值班室", "prop": "配电箱",
		"c": 16.8, "r": 10.5,
		"clue": {"dc": 0.0, "dr": 0.24, "y": 1.18},
		"clue_title": "配电室 · 保险丝规格牌",
		"clue_text": "「照明回路 10A，仪表回路 5A，总闸 20A。烧断的是照明回路，只换 10A 那一片，其余别动。」",
		"clue_hint": "读保险丝规格牌",
		"options": [
			{"id": "5A", "label": "5A 仪表片", "dc": -0.22, "dr": 0.0, "y": 1.18},
			{"id": "10A", "label": "10A 照明片", "dc": 0.0, "dr": 0.0, "y": 1.18},
			{"id": "20A", "label": "20A 总闸片", "dc": 0.22, "dr": 0.0, "y": 1.18},
		],
		"solution": ["10A"],
		"hint": "更换烧断的保险丝",
		"reward_title": "配电室 · 照明恢复",
		"reward_text": "灯管闪了两下，重新亮起。\n\n配电箱背后的走廊却还是黑的，黑暗里有一串脚步声，不紧不慢地朝你走过来，又停住。\n\n【门诊房间谜题 7/8 · 单人可解】",
		"scare": "黑暗里，脚步声停在了你身后。",
		"archive": true,
	},
	{
		"id": "c1_pharmacy_scale", "chapter": 1, "room": "药房", "prop": "称药天平",
		"c": 5.2, "r": 12.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.90},
		"clue_title": "药房 · 配药秤码单",
		"clue_text": "「朱砂三钱、铜钱七枚、灯油一盅。按药单顺序放砝码：三、七、五。」",
		"clue_hint": "读配药秤码单",
		"options": [
			{"id": "3", "label": "3 钱砝码", "dc": -0.22, "dr": 0.0, "y": 0.90},
			{"id": "5", "label": "5 钱砝码", "dc": 0.0, "dr": 0.0, "y": 0.90},
			{"id": "7", "label": "7 钱砝码", "dc": 0.22, "dr": 0.0, "y": 0.90},
		],
		"solution": ["3", "7", "5"],
		"hint": "依次放上砝码",
		"reward_title": "药房 · 称药核对",
		"reward_text": "天平刚好平衡。秤盘下压着一张领药回执：地西泮十支，领药人「周明远」，签收栏却写着「本人」。\n\n药柜最上层的一只抽屉，自己滑开了一寸。\n\n【门诊房间谜题 8/8 · 单人可解】",
		"scare": "药柜抽屉自己滑开了一寸。",
		"archive": true,
	},

	# ==================== 住院楼：9 房 ====================
	{
		"id": "c2_301_pages", "chapter": 2, "room": "301 病房", "prop": "病历碎片",
		"c": 2.5, "r": 2.4,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.86},
		"clue_title": "301 病房 · 残页说明",
		"clue_text": "「床头柜里散着三片撕碎的病历，按页码 1 → 2 → 3 拼回原样，就能看清被涂掉的诊断。」",
		"clue_hint": "读残页说明",
		"options": [
			{"id": "1", "label": "第 1 片", "dc": -0.22, "dr": 0.0, "y": 0.86},
			{"id": "2", "label": "第 2 片", "dc": 0.0, "dr": 0.0, "y": 0.86},
			{"id": "3", "label": "第 3 片", "dc": 0.22, "dr": 0.0, "y": 0.86},
		],
		"solution": ["1", "2", "3"],
		"hint": "拼合病历碎片",
		"reward_title": "301 病房 · 被涂掉的诊断",
		"reward_text": "三片拼好，涂改液下面露出一句话：「患者已于入院前死亡，床位保留至交班。」\n\n病床上的被子，慢慢隆起了一个人的轮廓。\n\n【住院房间谜题 1/9 · 单人可解】",
		"scare": "病床上的被子，缓慢隆起了。",
		"archive": true,
	},
	{
		"id": "c2_302_discharge", "chapter": 2, "room": "302 病房", "prop": "出院核对单",
		"c": 9.5, "r": 2.4,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.84},
		"clue_title": "302 病房 · 异常出院单",
		"clue_text": "「核对顺序：先看出院时间（22:00），再对床铃记录（22:40），最后对交班本补记（23:15）。三项全对上，才准归档。」",
		"clue_hint": "读异常出院单",
		"options": [
			{"id": "22:00", "label": "22:00 出院", "dc": -0.22, "dr": 0.0, "y": 0.84},
			{"id": "22:40", "label": "22:40 按铃", "dc": 0.0, "dr": 0.0, "y": 0.84},
			{"id": "23:15", "label": "23:15 补记", "dc": 0.22, "dr": 0.0, "y": 0.84},
		],
		"solution": ["22:00", "22:40", "23:15"],
		"hint": "核对出院与按铃时间",
		"reward_title": "302 病房 · 已出院患者",
		"reward_text": "三栏全对上了：病人 22:00 出院，22:40 铃却从 302 响起，23:15 护士长补记「无人应答」。\n\n枕头上的凹痕换了个位置，像刚有人翻过身。\n\n【住院房间谜题 2/9 · 单人可解】",
		"scare": "枕头上，多出一个新的压痕。",
		"archive": true,
	},
	{
		"id": "c2_303_radio", "chapter": 2, "room": "污洗间", "prop": "旧收音机",
		"c": 14.5, "r": 8.2,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.92},
		"clue_title": "303 转来 · 收音机刻痕",
		"clue_text": "从 303 病房挪到污洗间的旧收音机，旋钮旁用指甲刻着「93.7」。\n\n「调到这个频点，就能听见 303 最后的呼叫。」",
		"clue_hint": "看收音机刻痕",
		"options": [
			{"id": "88.5", "label": "88.5 MHz", "dc": -0.22, "dr": 0.0, "y": 0.92},
			{"id": "93.7", "label": "93.7 MHz", "dc": 0.0, "dr": 0.0, "y": 0.92},
			{"id": "101.2", "label": "101.2 MHz", "dc": 0.22, "dr": 0.0, "y": 0.92},
		],
		"solution": ["93.7"],
		"hint": "调收音机频点",
		"reward_title": "303 病房 · 求救广播",
		"reward_text": "沙沙声里挤出一个人的声音：「……307 的门别开，床下有人……」\n\n话没说完，电台自己关了，旋钮转回 93.7。\n\n【住院房间谜题 3/9 · 单人可解】",
		"scare": "收音机里传来一声贴着话筒的求救。",
		"archive": true,
	},
	{
		"id": "c2_304_hidden", "chapter": 2, "room": "治疗室", "prop": "床头暗格",
		"c": 2.5, "r": 9.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.88},
		"clue_title": "304 转来 · 藏物便条",
		"clue_text": "「他从 304 挪到治疗室时留了话：先翻枕头，再摸床底，最后拉开抽屉。别一次全翻，会碰响铃。」",
		"clue_hint": "读藏物便条",
		"options": [
			{"id": "枕头", "label": "翻枕头", "dc": -0.22, "dr": 0.0, "y": 0.88},
			{"id": "床底", "label": "摸床底", "dc": 0.0, "dr": 0.0, "y": 0.88},
			{"id": "抽屉", "label": "拉抽屉", "dc": 0.22, "dr": 0.0, "y": 0.88},
		],
		"solution": ["枕头", "床底", "抽屉"],
		"hint": "按便条搜寻暗格",
		"reward_title": "304 病房 · 藏起来的钥匙",
		"reward_text": "抽屉夹层里是一把不属于任何门的旧铜钥匙，柄上刻着「307 · 床下」。\n\n你弯腰时，床底有一只手缩了回去。\n\n【住院房间谜题 4/9 · 单人可解】",
		"scare": "床底伸出一只手，又缩了回去。",
		"archive": true,
	},
	{
		"id": "c2_305_photo", "chapter": 2, "room": "护士站", "prop": "撕碎的合照",
		"c": 10.0, "r": 8.8,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.90},
		"clue_title": "305 转来 · 照片背面",
		"clue_text": "「合照撕成三片。背面铅笔字：先对左角，再接中间那张脸，最后合上右半边。」",
		"clue_hint": "读照片背面铅笔字",
		"options": [
			{"id": "左", "label": "左角片", "dc": -0.22, "dr": 0.0, "y": 0.90},
			{"id": "中", "label": "中间片", "dc": 0.0, "dr": 0.0, "y": 0.90},
			{"id": "右", "label": "右半片", "dc": 0.22, "dr": 0.0, "y": 0.90},
		],
		"solution": ["左", "中", "右"],
		"hint": "还原撕碎的合照",
		"reward_title": "305 病房 · 消失的脸",
		"reward_text": "照片拼齐了：四名夜班护士站在 305 门口，中间那人的脸却在你眨眼之间淡成一片白。\n\n只剩胸牌还读得出「周明远」。\n\n【住院房间谜题 5/9 · 单人可解】",
		"scare": "照片里中间那张脸，慢慢淡掉了。",
		"archive": true,
	},
	{
		"id": "c2_306_medbox", "chapter": 2, "room": "配液间", "prop": "锁住的药箱",
		"c": 2.0, "r": 15.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.94},
		"clue_title": "306 转来 · 药箱标签",
		"clue_text": "「药箱密码就是床号：3、0、7。标签写着『仅 307 床 · 禁配』。」",
		"clue_hint": "读药箱标签",
		"options": [
			{"id": "3", "label": "数字 3", "dc": -0.22, "dr": 0.0, "y": 0.94},
			{"id": "0", "label": "数字 0", "dc": 0.0, "dr": 0.0, "y": 0.94},
			{"id": "7", "label": "数字 7", "dc": 0.22, "dr": 0.0, "y": 0.94},
		],
		"solution": ["3", "0", "7"],
		"hint": "拨开药箱锁扣",
		"reward_title": "306 病房 · 禁配药箱",
		"reward_text": "箱里没有药，只有十支空安瓿和一张配液签：「307 床，地西泮，配药人：值班护士——签名与领药人相同。」\n\n配液间的窗玻璃上，忽然响了两下敲击声。\n\n【住院房间谜题 6/9 · 单人可解】",
		"scare": "窗外有人敲了两下玻璃。",
		"archive": true,
	},
	{
		"id": "c2_307_identity", "chapter": 2, "room": "307 病房", "prop": "身份核对牌",
		"c": 14.6, "r": 2.4,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.92},
		"clue_title": "307 病房 · 核对顺序",
		"clue_text": "「按姓名 → 停摆时间 → 床号核对：周明远、00:00、307。三项一致才能签死亡时间。」",
		"clue_hint": "读身份核对顺序",
		"options": [
			{"id": "周明远", "label": "周明远", "dc": -0.22, "dr": 0.0, "y": 0.92},
			{"id": "00:00", "label": "00:00", "dc": 0.0, "dr": 0.0, "y": 0.92},
			{"id": "307", "label": "307 床", "dc": 0.22, "dr": 0.0, "y": 0.92},
		],
		"solution": ["周明远", "00:00", "307"],
		"hint": "核对身份与死亡时间",
		"reward_title": "307 病房 · 死亡时间",
		"reward_text": "三项一致。可死者的签名栏里，墨迹还没干，笔尖正对着你躺的那张床。\n\n床上的人忽然坐了起来，被褥下面却是空的。\n\n【住院房间谜题 7/9 · 单人可解】",
		"scare": "307 病床上的人，突然坐了起来。",
		"archive": true,
	},
	{
		"id": "c2_nurse_switchboard", "chapter": 2, "room": "住院楼走廊", "prop": "总机复核盘",
		"c": 10.8, "r": 5.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 1.22},
		"clue_title": "护士站 · 空床呼叫记录",
		"clue_text": "「已空置病房仍在呼叫：先按 301，再按 307，最后切断总机。单人值班也可以逐路复位。」",
		"clue_hint": "读空床呼叫记录",
		"options": [
			{"id": "301", "label": "301 路", "dc": -0.22, "dr": 0.0, "y": 1.22},
			{"id": "307", "label": "307 路", "dc": 0.0, "dr": 0.0, "y": 1.22},
			{"id": "total", "label": "总机", "dc": 0.22, "dr": 0.0, "y": 1.22},
		],
		"solution": ["301", "307", "total"],
		"hint": "逐路复位空床呼叫",
		"reward_title": "护士站 · 无人接听",
		"reward_text": "三路复位完，总机却还在响。听筒里传出你自己的声音：「护士，301 的床单送到了，可是人还在里面。」\n\n【住院房间谜题 8/9 · 单人可解】",
		"scare": "已空置的病房，仍在呼叫护士站。",
		"archive": true,
	},
	{
		"id": "c2_old_wing_ledger", "chapter": 2, "room": "值班室", "prop": "旧楼归档盘",
		"c": 9.5, "r": 15.0,
		"clue": {"dc": 0.0, "dr": -0.24, "y": 0.90},
		"clue_title": "旧楼 · 归档顺序单",
		"clue_text": "「旧楼三份封存件按时间归档：封楼通知（1993.11）→ 未填完的值班表 → 无名脚趾牌。核对完即可封箱。」",
		"clue_hint": "读旧楼归档顺序单",
		"options": [
			{"id": "封楼", "label": "封楼通知", "dc": -0.22, "dr": 0.0, "y": 0.90},
			{"id": "交班", "label": "值班表", "dc": 0.0, "dr": 0.0, "y": 0.90},
			{"id": "无名", "label": "脚趾牌", "dc": 0.22, "dr": 0.0, "y": 0.90},
		],
		"solution": ["封楼", "交班", "无名"],
		"hint": "按时间归档旧楼封存件",
		"reward_title": "旧楼 · 封存箱",
		"reward_text": "三份封存件叠齐，箱底压着一张没有日期的死亡证明，姓名一栏写着「无名」，床号写着「307」。\n\n太平间冷柜第三格的门，从里面自己合上了。\n\n【住院房间谜题 9/9 · 单人可解】",
		"scare": "冷柜第三格的门，自己合上了。",
		"archive": true,
	},
]

func step_key(id: String) -> String:
	return PREFIX + id + "_step"

func solved_key(id: String) -> String:
	return PREFIX + id + "_solved"

func clue_key(id: String) -> String:
	return PREFIX + id + "_clue"

func all() -> Array[Dictionary]:
	return DEFS

func def(id: String) -> Dictionary:
	for d in DEFS:
		if str(d["id"]) == id: return d
	return {}

func for_chapter(chapter: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in DEFS:
		if int(d["chapter"]) == chapter: out.append(d)
	return out

func is_solved(flags: Dictionary, id: String) -> bool:
	return bool(flags.get(solved_key(id), false))

func has_clue(flags: Dictionary, id: String) -> bool:
	return bool(flags.get(clue_key(id), false))

func step_of(flags: Dictionary, id: String) -> int:
	if is_solved(flags, id):
		var d: Dictionary = def(id)
		return int(d.get("solution", []).size())
	return clampi(int(flags.get(step_key(id), 0)), 0, int(def(id).get("solution", []).size()))

func valid_choice(id: String, choice: String) -> bool:
	if choice == "clue": return true
	var d: Dictionary = def(id)
	for o in d.get("options", []):
		if str(o["id"]) == choice: return true
	return false

# 统一动作入口。flags / journal 原地更新；返回给世界用于音效、字幕、惊吓与进度 FX。
# 结果字段：status(clue/advance/solved/reset/done)、hint、title、text、scare、
#           archives_delta、sound、choice、step、total。
func act(id: String, choice: String, flags: Dictionary, journal: Array) -> Dictionary:
	var d: Dictionary = def(id)
	if d.is_empty(): return {"status": "done", "hint": ""}
	var total: int = int(d["solution"].size())
	var out: Dictionary = {
		"status": "done", "hint": "", "title": str(d["prop"]), "text": "",
		"scare": "", "archives_delta": 0, "sound": "paper",
		"choice": choice, "step": step_of(flags, id), "total": total,
	}
	if is_solved(flags, id):
		out["hint"] = str(d["prop"]) + " · 已核对完成"
		return out
	if choice == "clue":
		if has_clue(flags, id):
			out["hint"] = str(d["clue_title"]) + " · 已读过"
			return out
		flags[clue_key(id)] = true
		journal.append({"title": str(d["clue_title"]), "text": str(d["clue_text"])})
		out["status"] = "clue"
		out["title"] = str(d["clue_title"])
		out["text"] = str(d["clue_text"])
		out["hint"] = str(d["clue_hint"]) + " · 已收进线索板"
		return out
	var step: int = step_of(flags, id)
	if step < total and str(d["solution"][step]) == choice:
		step += 1
		if step >= total:
			flags.erase(step_key(id))
			flags[solved_key(id)] = true
			journal.append({"title": str(d["reward_title"]), "text": str(d["reward_text"])})
			out["status"] = "solved"
			out["title"] = str(d["reward_title"])
			out["text"] = str(d["reward_text"])
			out["hint"] = str(d["prop"]) + " · 核对完成"
			out["scare"] = str(d.get("scare", ""))
			out["archives_delta"] = 1 if bool(d.get("archive", false)) else 0
			out["sound"] = "key"
		else:
			flags[step_key(id)] = step
			out["status"] = "advance"
			out["hint"] = str(d["hint"]) + "（%d / %d）" % [step, total]
			out["sound"] = "relay"
		out["step"] = step
		return out
	flags.erase(step_key(id))
	out["status"] = "reset"
	out["step"] = 0
	out["hint"] = str(d["prop"]) + " · 顺序不对，全部复位"
	out["sound"] = "lock"
	return out

func option_label(id: String, choice: String) -> String:
	var d: Dictionary = def(id)
	for o in d.get("options", []):
		if str(o["id"]) == choice: return str(o["label"])
	return ""
