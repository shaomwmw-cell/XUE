extends RefCounted

# 追逐只在房主或单人端寻路。0.5 米网格分帧构建，门状态变化只更新附近格点。
const STEP := 0.5
# 1.30 P1-4：出生点至少与所有活跃玩家保持这个距离，避免贴脸生成。
const SPAWN_MIN_DIST := 9.0
var grid := AStarGrid2D.new()
var built_rows := 0
var doors := {}
var world
var actor: CharacterActor
var route := PackedVector2Array()
var goal := Vector3.ZERO
var state := "sleep"
var think_time := 0.0
var grace := 25.0
var search_time := 0.0
var last_target := 0
var footstep := 0.0
var report_in := 0.0
var remote_pos := Vector3.ZERO
var remote_yaw := 0.0
var last_state := ""
var map_refresh := 0.0
var last_move := Vector3.ZERO
var moving := false
var hunt_cue := 0.0
var last_spawn_dist := 0.0

func setup(w) -> void:
	world = w
	grid.region = Rect2i(-70,-51,141,103)
	grid.cell_size = Vector2.ONE * STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()

func dispose() -> void:
	if is_instance_valid(actor): actor.queue_free()

func spawn(pos: Vector3) -> void:
	if not is_instance_valid(actor):
		actor = CharacterActor.new()
		world.horror.root.add_child(actor)
		actor.setup("m_white_dress")
		actor.set_shadows(false)
		preload("res://scripts/builder.gd").light(actor,Vector3(0,1.48,-0.36),Color("9ac9c4"),0.69,2.2)
	actor.position = pos
	actor.visible = true
	last_move = pos

func repel() -> void:
	grace = 10.0
	state = "retreat"
	route.clear()
	if is_instance_valid(actor): actor.hide()

func walkable(p: Vector3) -> bool:
	for offset in [Vector2.ZERO,Vector2(0.19,0),Vector2(-0.19,0),Vector2(0,0.19),Vector2(0,-0.19)]:
		if world.is_blocked(p.x+offset.x,p.z+offset.y): return false
	return true

func _mark(cell: Vector2i) -> void:
	if grid.is_in_boundsv(cell):
		grid.set_point_solid(cell,not walkable(Vector3(cell.x*STEP,0,cell.y*STEP)))

func build_map() -> bool:
	if built_rows < grid.region.size.y:
		for row in mini(2,grid.region.size.y-built_rows):
			for x in range(grid.region.position.x,grid.region.end.x):
				_mark(Vector2i(x,grid.region.position.y+ built_rows))
			built_rows += 1
		return false
	for id in world.doors:
		var door: Dictionary = world.doors[id]
		if doors.get(id) == door.open: continue
		doors[id] = door.open
		var center := cell_at(door.pos)
		for x in range(-4,5):
			for y in range(-4,5): _mark(center+Vector2i(x,y))
	return true

func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x/STEP),roundi(p.z/STEP))

func nearest(p: Vector3) -> Vector2i:
	var point := cell_at(p)
	for r in 4:
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				var cell := point+Vector2i(x,y)
				if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell): return cell
	return point

## 1.30 P1-4：所有活跃席位的位置（含倒地与躲藏者，避免贴脸复活/生成）。
func _active_positions(shift) -> Array:
	var out: Array = []
	var seats: Array = []
	for conn in shift.game.remote_targets.keys():
		var seat: int = int(shift.game.seat_of(int(conn)))
		if seat > 0 and not seats.has(seat): seats.append(seat)
	var myself: int = shift.me()
	if not seats.has(myself): seats.append(myself)
	for id in seats:
		var p: Vector3 = shift.position_of(id)
		if p.is_finite(): out.append(Vector3(p.x, 0, p.z))
	return out

func _visible_from(point: Vector3, players: Array) -> bool:
	for p in players:
		if world._clear_path(point + Vector3.UP * 1.55, p + Vector3.UP * 1.5, "item"): return true
	return false

## 在若干候选点里挑一个离所有人最远、且尽量隔墙的出生格。
func _spawn_point(shift) -> Vector3:
	var players: Array = _active_positions(shift)
	var preferred := Vector3(8, 0, -5.0) if shift.game.chapter == 0 else Vector3(9, 0, 0)
	var candidates: Array = [preferred, world.spawn_pos]
	for c in [[-8, -5], [8, 6], [-8, 6], [0, -10], [0, 10], [12, -10], [-12, 10]]:
		candidates.append(Vector3(float(c[0]), 0, float(c[1])))
	var best := Vector3.INF
	var best_score := -INF
	for point in candidates:
		var cell := nearest(point)
		var pos := Vector3(cell.x * STEP, 0, cell.y * STEP)
		if not walkable(pos): continue
		var min_d := 999.0
		for p in players: min_d = minf(min_d, pos.distance_to(p))
		# 隔墙（不通视）额外加分：脚步声可辨，但不会一睁眼就贴脸。
		var score: float = min_d + (0.0 if _visible_from(pos, players) else 4.0)
		if score > best_score:
			best_score = score
			best = pos
	if not best.is_finite(): return preferred
	last_spawn_dist = minf(best_score, 999.0)
	return best

## 出生/追逐时给 3D 定位音效；停电叠加追逐时补文字方位，保证能听声选藏身点。
func _direction_cue(shift, dark: bool) -> void:
	if not is_instance_valid(actor): return
	shift.game.audio.at("sc_step_slow", actor.position + Vector3.UP, 0.75 if dark else 0.5)
	if not dark: return
	var p: Vector3 = shift.position_of(last_target if last_target > 0 else shift.me())
	if not p.is_finite(): p = shift.game.player.global_position
	var rel: Vector3 = (actor.position - p).rotated(Vector3.UP, -shift.game.player.yaw)
	var side := "前方" if rel.z < -0.5 else ("身后" if rel.z > 0.5 else ("左侧" if rel.x < 0.0 else "右侧"))
	shift.game._show_subtitle("停电了：脚步声在" + side + "，往反方向找更衣柜。", 2.2)

## 救援后的撤离窗口：延长静默期并给一次远离方向的提示。
func rescue_window(shift) -> void:
	repel()
	grace = maxf(grace, 14.0)
	if shift != null and is_instance_valid(actor):
		shift.game.audio.at("sc_whisper1", actor.position + Vector3.UP, 0.5)
		shift.game._show_subtitle("她退开了，趁现在沿反方向撤离。", 3.0)

func path_to(destination: Vector3) -> void:
	goal = destination
	var start := nearest(actor.position)
	var end := nearest(goal)
	if not grid.is_in_boundsv(start) or not grid.is_in_boundsv(end): return
	route = grid.get_point_path(start,end,true)
	if route.size() > 1: route.remove_at(0)

func patrol() -> void:
	var points: Array = world.equipment.units.values()
	points.shuffle()
	for unit in points:
		var pos: Vector3 = unit.pos + unit.node.basis.z * 1.2
		pos.y = 0
		if actor.position.distance_to(pos) < 4.0: continue
		path_to(pos)
		if route.size() > 2: return

func detect(shift) -> int:
	var ids: Array = []
	for conn in shift.game.remote_targets.keys():
		var seat: int = int(shift.game.seat_of(int(conn)))
		if seat > 0: ids.append(seat)
	ids.append(shift.me())
	var closest := INF
	var target := 0
	for id in ids:
		if shift.status.has(str(id)): continue
		var p: Vector3 = shift.position_of(id)
		if world.equipment.inside(p): continue
		var offset := p - actor.position
		var d := offset.length()
		if d > 18.0 or d >= closest: continue
		var local: bool = id == shift.me()
		var peer: Dictionary = shift.game.remote_targets.get(int(shift.game.conn_by_seat.get(id, id)),{})
		var flash: bool = shift.game.player.flash_on if local else peer.flash
		var crouch: bool = shift.game.player.crouching if local else peer.crouch
		var speed: float = shift.game.player.move01 * 4.6 if local else peer.velocity.length()
		if local and not shift.game.player.input_enabled: speed = 0.0
		var heard := not crouch and speed > 0.4 and d < (10.5 if speed > 3.3 else 3.4)
		var front := -actor.global_basis.z.dot(offset.normalized()) > 0.25
		var range_m := 18.0 if flash else (5.5 if crouch else 11.5)
		var sight: bool = (front or flash or d < 2.1) and d <= range_m and world._clear_path(actor.position+Vector3.UP*1.55,p+Vector3.UP*(1.0 if crouch else 1.5),"item")
		if sight or heard:
			target = id
			closest = d
	return target

func think(shift) -> void:
	var target := detect(shift)
	if target != 0:
		var p: Vector3 = shift.position_of(target)
		p.y = 0
		state = "chase"
		last_target = target
		search_time = 6.0
		if actor.position.distance_to(p) < 1.1 and world._clear_path(actor.position+Vector3.UP,p+Vector3.UP,"item"):
			shift.catch_player(target)
			repel()
			return
		if goal.distance_to(p) > 0.45 or route.is_empty(): path_to(p)
	elif search_time > 0.0:
		state = "search"
		if route.is_empty(): actor.rotate_y(0.56)
	elif state != "patrol" or route.is_empty():
		state = "patrol"
		patrol()

func advance(delta: float, speed: float) -> void:
	if route.is_empty(): return
	var point := Vector3(route[0].x,0,route[0].y)
	var p := actor.position.move_toward(point,delta*speed)
	if not walkable(p):
		route.clear()
		return
	var dir := point - actor.position
	if dir.length_squared() > 0.0001:
		actor.rotation.y = lerp_angle(actor.rotation.y,atan2(-dir.x,-dir.z),minf(1,delta*12.0))
	actor.position = p
	if p.distance_to(point) < 0.035: route.remove_at(0)

func receive(data: Array) -> void:
	if data.size() != 6: return
	state = data[1]
	remote_pos = Vector3(data[2],0,data[3])
	remote_yaw = float(data[4])
	last_target = int(data[5])
	if state == "retreat":
		if is_instance_valid(actor): actor.hide()
	elif not is_instance_valid(actor) or not actor.visible:
		spawn(remote_pos)

func tick(delta: float,shift) -> void:
	if shift.authority():
		map_refresh -= delta
		if map_refresh <= 0.0:
			if not build_map(): return
			map_refresh = 0.3
		grace -= delta
		if grace > 0.0: return
		if state == "sleep" or state == "retreat":
			if not (world.flags.has("handover") or world.flags.has("nurse_log") or world.flags.has("circuit")): return
			var point := _spawn_point(shift)
			spawn(point)
			state = "patrol"
			search_time = 0
			hunt_cue = 0.0
			patrol()
			# 出生即给一次可辨识的方向提示，玩家能据此挑藏身点。
			_direction_cue(shift, shift.director != null and shift.director.dark_time > 0.0)
		search_time -= delta
		think_time -= delta
		if think_time <= 0:
			think_time = 0.24
			think(shift)
		advance(minf(delta,0.08),3.62 if state == "chase" else 1.23)
		# 停电与追逐叠加时仍保留方向提示（3D 脚步声 + 文字方位）。
		hunt_cue -= delta
		if state == "chase" and hunt_cue <= 0.0:
			var dark: bool = shift.director != null and shift.director.dark_time > 0.0
			hunt_cue = 1.4 if dark else 2.6
			_direction_cue(shift, dark)
		report_in -= delta
		if shift.online() and (report_in <= 0 or last_state != state):
			report_in = 0.18
			shift.game.net.send_event("shift_hunt", JSON.stringify([shift.game.chapter,state,actor.position.x,actor.position.z,actor.rotation.y,last_target]))
	else:
		if not is_instance_valid(actor) or not actor.visible: return
		actor.position = actor.position.lerp(remote_pos,minf(1.0,delta*10.0))
		actor.rotation.y = lerp_angle(actor.rotation.y,remote_yaw,minf(1.0,delta*10.0))
	if state != last_state and state == "chase":
		shift.game.audio.at("sc_stinger2",actor.position+Vector3.UP,0.9)
		if last_target == shift.me(): shift.game._show_subtitle("她看见你了。关灯，转过拐角，找更衣柜！")
	last_state = state
	moving = actor.position.distance_squared_to(last_move) > 0.000001
	last_move = actor.position
	actor.set_motion(moving,0.9 if state == "chase" else 0.46)
	footstep -= delta
	if moving and footstep <= 0:
		footstep = 0.34 if state == "chase" else 0.71
		shift.game.audio.at("sc_step_slow",actor.position,0.62)
