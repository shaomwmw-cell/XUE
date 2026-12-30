extends SceneTree
# 1.30 P1-4：出生点避让所有活跃玩家、隔墙优先、停电叠加追逐的方向提示、救援撤离窗口。

const Hunter = preload("res://scripts/ward_hunter.gd")

class EquipStub extends RefCounted:
	var units := {}
	func inside(_p: Vector3) -> bool: return false

class WorldStub extends Node3D:
	var spawn_pos := Vector3(0, 0, 8)
	var flags := {"circuit": true}
	var doors := {}
	var equipment = EquipStub.new()
	var horror
	func is_blocked(x: float, z: float) -> bool:
		if absf(x) > 20.0 or absf(z) > 20.0: return true
		return absf(x) < 0.25 and absf(z) < 8.0
	func _clear_path(a: Vector3, b: Vector3, _kind: String) -> bool:
		for i in range(1, 20):
			var p: Vector3 = a.lerp(b, float(i) / 20.0)
			if absf(p.x) < 0.25 and absf(p.z) < 8.0: return false
		return true

class NetStub extends RefCounted:
	var events := []
	func send_event(kind: String, text: String) -> void: events.append([kind, text])

class AudioStub extends RefCounted:
	var cues := []
	func at(id: String, point: Vector3, volume := 1.0, cooldown := 170) -> void:
		cues.append([id, point, volume])

class ShiftStub extends RefCounted:
	var game
	var director
	var status := {}
	func me() -> int: return 1
	func seat_of(conn: int) -> int: return game.seat_of(conn)
	func position_of(id: int) -> Vector3: return game.position_of(id)
	func authority() -> bool: return true
	func online() -> bool: return true

class GameStub extends RefCounted:
	var chapter := 0
	var remote_targets := {}
	var conn_by_seat := {}
	var member_ids := [1, 2]
	var player_pos := Vector3(0, 0, -12)
	var player_yaw := 0.0
	var subtitles := []
	var audio = AudioStub.new()
	var net = NetStub.new()
	var player
	func seat_of(conn: int) -> int: return int(conn)
	func my_seat_id() -> int: return 1
	func position_of(id: int) -> Vector3:
		if id == 1: return player_pos
		return remote_targets.get(id, {}).get("p", Vector3.INF)
	func _show_subtitle(t: String, hold: float = 3.6) -> void: subtitles.append(t)

class HunterStub extends Hunter:
	var last_spawn := Vector3.INF
	func spawn(pos: Vector3) -> void:
		last_spawn = pos
		last_move = pos

var fails := 0
var h
var w
var shift
var game

func ck(ok: bool, txt: String) -> void:
	print("PASS " if ok else "FAIL ", txt)
	if not ok: fails += 1

func _initialize() -> void:
	call_deferred("run")

func min_dist(pos: Vector3) -> float:
	var d := INF
	for p in h._active_positions(shift): d = minf(d, pos.distance_to(p))
	return d

func run() -> void:
	w = WorldStub.new()
	root.add_child(w)
	game = GameStub.new()
	game.player = {"global_position": game.player_pos, "yaw": game.player_yaw,
		"flash_on": true, "crouching": false, "move01": 0.0, "input_enabled": true}
	game.remote_targets[2] = {"p": Vector3(0, 0, 12), "flash": true, "crouch": false,
		"velocity": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0}
	game.conn_by_seat[2] = 2
	shift = ShiftStub.new()
	shift.game = game
	shift.director = {"dark_time": 0.0}
	h = HunterStub.new()
	h.setup(w)
	for i in 60:
		if h.build_map(): break
	h.actor = CharacterActor.new()   # 不 setup，避免加载模型

	# 两人分居走廊两端
	var players: Array = h._active_positions(shift)
	ck(players.size() == 2, "收集本地与远端两名活跃玩家位置")
	ck(players[0].distance_to(players[1]) > 20.0, "两人分居走廊两端")

	var worst := INF
	for i in 12:
		game.player_pos = Vector3(float(i) - 6.0, 0, -12.0)
		game.remote_targets[2]["p"] = Vector3(6.0 - float(i), 0, 12.0)
		var pos: Vector3 = h._spawn_point(shift)
		ck(pos.is_finite() and h.walkable(pos), "出生点落在可走格（第 %d 次）" % (i + 1))
		var d := min_dist(pos)
		worst = minf(worst, d)
		ck(d > 4.0, "无贴脸生成：出生点与最近玩家 %.2f m（第 %d 次）" % [d, i + 1])
	ck(worst >= 6.0, "重复触发追逐时最差出生距离 %.2f m 仍不贴脸" % worst)
	ck(h.last_spawn_dist >= Hunter.SPAWN_MIN_DIST, "出生点评分达到 SPAWN_MIN_DIST 门槛")
	ck(not h._visible_from(Vector3(8, 0, 0), [Vector3(-8, 0, 0)]), "隔墙候选不通视，优先作为出生点")

	# tick 生成分支：grace 归零、状态 sleep、主线旗标已达成
	game.player_pos = Vector3(0, 0, -12)
	game.remote_targets[2]["p"] = Vector3(0, 0, 12)
	h.grace = 0.0
	h.state = "sleep"
	h.tick(0.1, shift)
	ck(h.last_spawn.is_finite(), "tick 生成分支调用了 spawn")
	ck(h.state == "patrol", "生成后进入巡逻")
	ck(min_dist(h.last_spawn) > 4.0, "tick 实际出生点同样避让玩家")
	var cues0: int = game.audio.cues.size()
	ck(cues0 > 0 and str(game.audio.cues[0][0]) == "sc_step_slow", "出生即给 3D 定位脚步声提示")

	# 停电与追逐叠加时保留方位提示
	shift.director["dark_time"] = 3.0
	h.state = "chase"
	h.last_target = 1
	h.hunt_cue = 0.0
	var subs0: int = game.subtitles.size()
	h.tick(0.1, shift)
	ck(game.subtitles.size() > subs0, "停电叠加追逐时补文字方位提示")
	var cue_found := false
	for s in game.subtitles:
		if str(s).find("脚步声在") >= 0 and str(s).find("更衣柜") >= 0: cue_found = true
	ck(cue_found, "字幕给出可辨识方向与藏身点")

	# 救援后的撤离窗口
	h.route.append(Vector2(1, 1))
	h.rescue_window(shift)
	ck(h.state == "retreat" and h.grace >= 14.0, "救援后进入 14 秒撤离窗口")
	ck(h.route.is_empty(), "撤离窗口清空追逐路线")
	ck(game.subtitles[game.subtitles.size() - 1].find("撤离") >= 0, "救援后提示沿反方向撤离")

	print("HUNTER_FAILURES=", fails)
	quit(1 if fails > 0 else 0)
