extends RefCounted

const ScarePool = preload("res://scripts/scare_pool.gd")

# 房主抽取事件和目标。替身沿一段确认畅通的路接近，再转身引路。
var timer := 26.0
var deck: Array = []
var double: CharacterActor
var age := 0.0
var origin := Vector3.ZERO
var subject := 0
var backup := Vector3.ZERO
var fading := false
var dark_time := 0.0
var world
# 1.29 P0-04：房主分配的共享异象编号 / 开始时间 / 持续时长，迟到者只播剩余阶段。
var host_seq := 0
var seen_eids: Dictionary = {}

# 1.32 P2：种子化事件池 + 间隔与互斥规则，保留可识别破绽，且不挡唯一出口。
const MIN_GAP := 18.0
const EXIT_KEEP := 5.0
const COOLDOWN := {"blackout": 46.0, "double": 60.0, "shadow": 26.0, "echo": 22.0}
var pool: Array = []
var pool_i := 0
var glitch := 1
var cooldowns: Dictionary = {}
var event_log: Array = []
var last_event := ""
var last_at := 0
# 1.33：变体参数与渐进阶段。double_ttl 让替身按 spec 的持续时间退场。
var double_ttl := 12.0
var stage := 0

func set_pool(p: Array, g: int) -> void:
	pool = p.duplicate()
	pool_i = 0
	glitch = maxi(1, int(g))
	cooldowns.clear()
	event_log.clear()
	last_event = ""
	last_at = 0
	deck.clear()
	double_ttl = 12.0
	stage = 0

func dispose() -> void:
	if is_instance_valid(double): double.queue_free()
	if dark_time > 0: light(1.0)
	pool.clear()
	cooldowns.clear()

func _near_exit(p: Vector3, shift) -> bool:
	var w = shift.get("world")
	if w == null: return false
	var doors = w.get("doors")
	if not (doors is Dictionary): return false
	for d in doors.values():
		if bool(d.get("clear", false)) and Vector2(p.x - d.pos.x, p.z - d.pos.z).length() < EXIT_KEEP:
			return true
	return false

func _allowed(event: String, shift) -> bool:
	# 1.33：event 可以是 96 条变体 id 或旧裸类型名，统一按 spec.kind 分组判定。
	var kind: String = ScarePool.kind_of(event)
	var now: int = Time.get_ticks_msec()
	if kind == last_event: return false
	if int(cooldowns.get(kind, 0)) > now: return false
	# 停电 / 替身 / 追逐 / 12 秒合闸窗口互斥，避免叠加成不可辨识或打断规则。
	var dl = shift.get("breaker_deadline")
	var deadline: int = int(dl) if dl != null else 0
	var hunter = shift.get("hunter")
	var chasing: bool = hunter != null and str(hunter.get("state")) != "sleep"
	if kind == "blackout" and (dark_time > 0 or deadline > 0): return false
	if kind == "double" and is_instance_valid(double): return false
	if kind in ["blackout", "double"] and chasing: return false
	return true

func _next_event() -> String:
	# 未收到房主种子（测试桩 / 开局前的极短窗口）时回退到默认池，行为保持可用。
	if pool.is_empty(): pool = ["echo", "shadow", "blackout", "double"]
	var e: String = str(pool[pool_i])
	pool_i = (pool_i + 1) % pool.size()
	return e

func _event_ready(shift) -> bool:
	# 调度层检查间隔与互斥；不合规则只等待并短重试，不跳过事件（池顺序仍由种子决定）。
	var now: int = Time.get_ticks_msec()
	if last_at > 0 and now - last_at < int(MIN_GAP * 1000.0): return false
	if pool.is_empty(): return false
	return _allowed(ScarePool.kind_of(str(pool[pool_i])), shift)

func light(level: float) -> void:
	for lamp in world.room_lamps: world._power(lamp,level)

func choose(shift) -> Array:
	var ids: Array = []
	for conn in shift.game.remote_targets.keys():
		var seat: int = int(shift.game.seat_of(int(conn)))
		if seat > 0: ids.append(seat)
	ids.append(shift.me())
	ids.shuffle()
	var id := 0
	for candidate in ids:
		if not shift.status.has(str(candidate)) and not world.equipment.inside(shift.position_of(candidate)):
			id = candidate
			break
	if not id: return []
	var p: Vector3 = shift.position_of(id)
	var conn: int = int(shift.game.conn_by_seat.get(id, id))
	var yaw: float = shift.game.player.yaw if id == shift.me() else float(shift.game.remote_targets.get(conn, {}).get("yaw", 0.0))
	# 1.33：预览当前池条目的参数（不消耗），落点偏好与灯闪按变体调整。
	var preview: String = str(pool[pool_i]) if not pool.is_empty() else ""
	var sp: Dictionary = ScarePool.spec(preview)
	var at := p
	for a in [0.0,0.65,-0.65,1.57,-1.57,PI]:
		for dist in _distances(sp):
			var spot: Vector3 = p + Vector3.FORWARD.rotated(Vector3.UP,yaw+a) * float(dist)
			spot.y = 0
			if clear_floor(p,spot) and not _near_exit(spot, shift):
				at = spot
				break
		if at != p: break
	if at == p: return []
	# 1.32 P2：随机事件落点离唯一出口至少 EXIT_KEEP，不挡通关门。
	if _near_exit(at, shift): return []
	var event: String = _next_event()
	if sp.is_empty(): sp = ScarePool.spec(event)
	var kind: String = str(sp.get("kind", event))
	cooldowns[kind] = Time.get_ticks_msec() + int(float(COOLDOWN.get(kind, 30.0)) * 1000.0)
	last_event = kind
	last_at = Time.get_ticks_msec()
	event_log.append(event)
	stage = ScarePool.stage_by_count(event_log.size())
	var skin: String = shift.game.player.char_id
	if not shift.game.remote_actors.is_empty():
		skin = shift.game.remote_actors.values().pick_random().char_id
	host_seq += 1
	var ttl_ms: int = int(float(sp.get("ttl", 8.0)) * 1000.0)
	# 1.33：data[1] 由裸类型名升级为变体 id（旧裸类型名仍兼容）；
	# 各端用 ScarePool.spec(id) 查同一份参数，字段数保持 11 不变，联机协议不扩容。
	return [shift.game.chapter,event,id,at.x,at.z,skin,p.x,p.z,host_seq,Time.get_ticks_msec(),ttl_ms]

func _distances(sp: Dictionary) -> Array:
	var out: Array = [6.5,4.5,2.5]
	if sp.is_empty(): return out
	var d: float = float(sp.get("dist", 6.5))
	out.erase(d)
	out.push_front(d)
	return out

func clear_floor(a: Vector3,b: Vector3) -> bool:
	for i in range(1,21):
		var pos := a.lerp(b,i/20.0)
		if world.is_blocked(pos.x,pos.z): return false
	return world._clear_path(a+Vector3.UP,b+Vector3.UP,"item")

func play(data: Array, shift) -> void:
	if data.size() < 8: return
	var eid := int(data[8]) if data.size() > 8 else 0
	var t0 := maxi(1, int(data[9])) if data.size() > 9 else Time.get_ticks_msec()
	var ttl_ms := int(data[10]) if data.size() > 10 else 12000
	if eid > 0:
		if seen_eids.has(eid): return
		seen_eids[eid] = true
	var remain: float = maxf(0.0, float(ttl_ms - (Time.get_ticks_msec() - t0)) * 0.001) if t0 > 0 else float(ttl_ms) * 0.001
	if remain <= 0.3: return
	var at := Vector3(data[3],0,data[4])
	# 1.33：变体参数由 id 纯查表得到，房主与所有端、重连与迟到加入完全一致。
	var variant: String = str(data[1])
	var sp: Dictionary = ScarePool.spec(variant)
	var kind: String = ScarePool.kind_of(variant)
	match kind:
		"blackout":
			dark_time = maxf(0.4, remain)
			light(0.04)
			shift.game.audio.at("sc_fluorescent",at+Vector3.UP*2.8)
			world.horror.slam(at)
		"shadow":
			world.horror.watcher(at,0,remain,true,eid)
			world.horror_flicker(at + Vector3.UP*3,minf(2.5, remain),false)
			world.horror.whisper_at(at+Vector3.UP)
		"echo":
			world.horror.behind_local(shift.game.player.camera)
			world.horror_flicker(at + Vector3.UP*3,minf(1.9, remain),false)
		"double":
			double_ttl = float(sp.get("ttl", 12.0))
			if is_instance_valid(double): double.queue_free()
			double = CharacterActor.new()
			world.horror.root.add_child(double)
			if not double.setup(data[5]):
				double.queue_free()
				double = null
				return
			double.set_shadows(false)
			double.position = at
			double.set_motion(true,0.45)
			origin = at
			age = maxf(0.0, double_ttl - remain)
			subject = int(data[2])
			backup = Vector3(data[6],0,data[7])
			fading = age > double_ttl * 0.5
	_ambient_fx(sp, at, shift)

func _ambient_fx(sp: Dictionary, at: Vector3, shift) -> void:
	# 渐进环境变化：全部复用现有 horror_fx / world 接口；桩缺方法时安静跳过。
	if sp.is_empty(): return
	var hx = world.get("horror")
	var a = shift.game.get("audio")
	var cam = shift.game.player.get("camera") if shift.game.get("player") != null else null
	if a != null and a.has_method("at") and str(sp.get("cue", "")) != "":
		a.at(str(sp.cue), at + Vector3.UP*1.6)
	var text: String = str(sp.get("text", ""))
	if text != "" and shift.game.has_method("_show_subtitle"):
		shift.game._show_subtitle(text)
	var flick: float = float(sp.get("flicker", 0.0))
	if stage >= 1: flick += 0.4
	if flick > 0.0 and world.has_method("horror_flicker"):
		world.horror_flicker(at + Vector3.UP*3, minf(2.5, flick), false)
	if hx == null: return
	match str(sp.get("fx", "none")):
		"drop": if hx.has_method("drop"): hx.drop(at + Vector3.UP*1.4, "tray", "extra_clatter", 0.2)
		"papers": if hx.has_method("drop"): hx.drop(at + Vector3.UP*1.1, "papers", "extra_whisper", 0.3)
		"wheelchair": if hx.has_method("roll_wheelchair"): hx.roll_wheelchair(at, 0.0, 1.3, 0.2, 2.2)
		"apparition": if hx.has_method("watcher"): hx.watcher(at, 0.0, minf(6.0, float(sp.get("ttl", 6.0))), false, 0)
		"stinger": if hx.has_method("stinger"): hx.stinger("2", 0.62)
		"steps": if cam != null and hx.has_method("steps_behind"): hx.steps_behind(cam)
		"hum": if hx.has_method("hum"): hx.hum(at)
	# 后期阶段补一层无实体的低频氛围，环境随进度逐渐"活"起来。
	if stage >= 2 and hx.has_method("hum"): hx.hum(at)

func tick(delta: float,shift) -> void:
	if dark_time > 0:
		dark_time -= delta
		if dark_time <= 0: light(1.0)
	if is_instance_valid(double):
		age += delta
		var p: Vector3 = shift.position_of(subject)
		if not p.is_finite(): p = backup
		p.y = 0
		if age > double_ttl * 0.5 and not fading:
			fading = true
			shift.game.audio.at("sc_whisper1",double.position + Vector3.UP)
			shift.game._show_subtitle("「跟我走，灯亮的地方不安全。」")
		var goal := origin if fading else p
		var distance := double.position.distance_to(goal)
		var moving := distance > (0.2 if fading else 1.75)
		if moving:
			var step := double.position.move_toward(goal,delta * (2.5 if fading else 1.6))
			if not world.is_blocked(step.x,step.z): double.position = step
			else: moving = false
		if distance > 0.12: double.look_at(goal)
		double.set_motion(moving,0.55)
		if age > double_ttl:
			world.horror_flicker(double.position,1.4,false)
			double.queue_free()
			double = null
	if not shift.authority() or shift.intensity == 0: return
	timer -= delta
	if timer > 0: return
	timer = randf_range(31.0,53.0) / (1.55 if shift.intensity == 2 else 1.0)
	if not _event_ready(shift):
		timer = minf(timer, 6.0)
		return
	var data := choose(shift)
	if data.is_empty():
		timer = minf(timer, 6.0)
		return
	if shift.online(): shift.game.net.send_event("shift_haunt",JSON.stringify(data))
	play(data,shift)
