extends RefCounted

# 1.12 旁白台词表：id -> 文本；对应语音在 res://assets/voice/<id>.res（16kHz 单声道）。
# 1.12 语音由 tools/env_pass/opt_19/gen_voice.py（edge-tts）生成；1.20 起改由 tools/voice/gen_voice_emo.py（EmotiVoice，带情绪语气）重配。
# 改动台词请两处同步。
const LINES := {
	"c0_intro": "凌晨三点，市立二院。我是周明远，今晚替人顶夜班。先去导诊台，翻一翻交接记录。",
	"c0_handover": "交接夹上写着，挂号处的钥匙留在导诊台。值班室那只红签抽屉，得用两把钥匙一起开。",
	"c0_west_open": "挂号处的门开了。窗口旁边，应该留着药房的钥匙。",
	"c0_register": "挂号簿的最后一页被撕掉了。窗口边挂着药房钥匙，拿上它，穿过候诊区去药房。",
	"c0_rx_open": "药房到了。配药桌上有一张配药单，先看看上面写了什么。",
	"c0_rx_order": "茯苓，柴胡，甘草，半夏。按这个顺序，拉开西墙药柜的四只药屉。",
	"c0_med_solved": "四只药屉都开了。领药单上的名字，是周明远。拿上配药桌上的值班室钥匙。",
	"c0_duty_open": "值班室的门开了。保安门禁卡就在桌上，拿到它，去开后廊铁门。",
	"c0_badge": "门禁卡到手了。电梯厅东侧的后廊铁门，用这张卡就能打开。",
	"c0_gate_open": "后廊铁门开了。门后是通往住院楼的连廊，白灯笼在雾里晃了一下。",
	"c0_figure": "刚才走廊尽头，是不是站着一个人？",
	"c0_figure2": "铁门旁边，站着一个穿白衣的人。她好像，在等我过去。",
	"c1_intro": "住院楼三层。先去护士站，翻开交班本，看看三零七病房是怎么回事。",
	"c1_nurse_log": "交班本上写着，三零七的钥匙挂在护士站墙上。把它取下来。",
	"c1_ward_key": "三零七的钥匙。病房就在走廊北侧。",
	"c1_ward_open": "三零七病房开了。床头柜里，应该留着后廊的值班钥匙。",
	"c1_duty_key": "值班钥匙到手。走廊东端的后廊铁门，就等它了。",
	"c1_gate_open": "铁门开了。门后是通往旧楼的连廊。",
	"c1_figure": "走廊那头，好像站着一个人。",
}

static func text(id: String) -> String:
	return String(LINES.get(id, ""))

static func has_voice(id: String) -> bool:
	return ResourceLoader.exists("res://assets/voice/" + id + ".res")
