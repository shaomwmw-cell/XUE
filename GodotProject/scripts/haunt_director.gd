extends RefCounted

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

func dispose() -> void:
	if is_instance_valid(double): double.queue_free()
	if dark_time > 0: light(1.0)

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
	var at := p
	for a in [0.0,0.65,-0.65,1.57,-1.57,PI]:
		for dist in [6.5,4.5,2.5]:
			var spot: Vector3 = p + Vector3.FORWARD.rotated(Vector3.UP,yaw+a) * dist
			spot.y = 0
			if clear_floor(p,spot):
				at = spot
				break
		if at != p: break
	if at == p: return []
	if deck.is_empty():
		deck = ["echo","shadow","blackout","double"]
		deck.shuffle()
	var event: String = deck.pop_back()
	var skin: String = shift.game.player.char_id
	if not shift.game.remote_actors.is_empty():
		skin = shift.game.remote_actors.values().pick_random().char_id
	host_seq += 1
	var ttl_ms: int = int({"shadow": 9000, "blackout": 4600, "echo": 5000, "double": 12000}.get(event, 8000))
	return [shift.game.chapter,event,id,at.x,at.z,skin,p.x,p.z,host_seq,Time.get_ticks_msec(),ttl_ms]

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
	match data[1]:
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
			age = maxf(0.0, 12.0 - remain)
			subject = int(data[2])
			backup = Vector3(data[6],0,data[7])
			fading = age > 6.0

func tick(delta: float,shift) -> void:
	if dark_time > 0:
		dark_time -= delta
		if dark_time <= 0: light(1.0)
	if is_instance_valid(double):
		age += delta
		var p: Vector3 = shift.position_of(subject)
		if not p.is_finite(): p = backup
		p.y = 0
		if age > 6 and not fading:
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
		if age > 12.0:
			world.horror_flicker(double.position,1.4,false)
			double.queue_free()
			double = null
	if not shift.authority() or shift.intensity == 0: return
	timer -= delta
	if timer > 0: return
	timer = randf_range(31.0,53.0) / (1.55 if shift.intensity == 2 else 1.0)
	var data := choose(shift)
	if data.is_empty(): return
	if shift.online(): shift.game.net.send_event("shift_haunt",JSON.stringify(data))
	play(data,shift)
