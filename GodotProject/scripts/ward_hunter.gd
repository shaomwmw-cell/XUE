extends RefCounted

# 追逐只在房主或单人端寻路。0.5 米网格分帧构建，门状态变化只更新附近格点。
const STEP := 0.5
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
			var point := Vector3(8,0,-5.0) if shift.game.chapter == 0 else Vector3(9,0,0)
			if shift.game.player.position.distance_to(point) < 6: point = world.spawn_pos
			var cell := nearest(point)
			spawn(Vector3(cell.x*STEP,0,cell.y*STEP))
			state = "patrol"
			search_time = 0
			patrol()
		search_time -= delta
		think_time -= delta
		if think_time <= 0:
			think_time = 0.24
			think(shift)
		advance(minf(delta,0.08),3.62 if state == "chase" else 1.23)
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
