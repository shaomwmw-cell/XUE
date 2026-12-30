extends Control

const U = preload("res://scripts/night_ui.gd")
var game
var code := ""
var digits: Label
var caption: Label
var stage: SubViewport
var lens: Camera3D
var panel: Panel
var keypad: Panel
var channel := 0
var on_code: Callable
var feed_time := 0.0

func setup(host) -> void:
	game = host
	U.put(game.ui_frame,self,0,0,1280,720)
	U.rect(self,0,0,1280,720,Color("010908eb"))
	panel = U.panel(self,270,76,740,568)
	caption = U.label(panel,"",32,18,650,48,23,U.TEAL)
	var monitor := SubViewportContainer.new()
	U.put(panel,monitor,36,80,668,370)
	monitor.stretch = true
	stage = SubViewport.new()
	monitor.stretch_shrink = 2 if host.phone else 1
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	monitor.add_child(stage)
	lens = Camera3D.new()
	lens.fov = 68
	lens.far = 38.0
	stage.add_child(lens)
	U.button(panel,"切换镜头",36,478,320,60,true).pressed.connect(func(): _channel(1-channel))
	U.button(panel,"离开监控",384,478,320,60).pressed.connect(close)
	keypad = U.panel(self,412,66,456,588)
	U.label(keypad,"档案保险柜",36,14,384,46,24,U.TEAL,HORIZONTAL_ALIGNMENT_CENTER)
	digits = U.label(keypad,"",36,66,384,70,32,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 12:
		var key: String = ["1","2","3","4","5","6","7","8","9","清除","0","返回"][i]
		U.button(keypad,key,36+(i%3)*132,152+(i/3)*104,120,92,i==9,23).pressed.connect(_press.bind(key))
	hide()

func open(is_screen: bool) -> void:
	if game.phone: game.deck.release_all()
	game.player.input_enabled = false
	game.player.release_mouse()
	keypad.visible = not is_screen
	panel.visible = is_screen
	show()
	if is_screen: _channel(0)
	else: _press("清除")

func _channel(index: int) -> void:
	channel = index
	var w = game.world
	var unit: Dictionary = w.equipment.units["unit_%d" % index]
	var secret: String = w.equipment.CODES[game.chapter]
	var base: String = ("西路  /  封条前两位  " + secret.left(2)) if index == 0 else ("东路  /  封条末位  " + secret.right(1))
	# 1.32 P2：保留可识别的破绽 —— 监控里的人数比在岗人数多，且由本局种子决定。
	var live: int = 1
	if game.net != null and bool(game.net.get("active")):
		live = maxi(1, game.member_ids.size())
	var extra: int = int(game.shift.case.get("glitch", 1))
	caption.text = base + "  ·  画面多 %d 人" % extra
	lens.global_position = unit.pos + unit.node.basis.z * 0.22 + Vector3.UP * 1.45
	lens.look_at(lens.global_position + unit.node.basis.z * 5.0 - Vector3.UP * 1.9)
	feed_time = 0

func _process(delta: float) -> void:
	if not visible or not panel.visible: return
	feed_time -= delta
	if feed_time <= 0.0:
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		feed_time = 0.125

func _press(key: String) -> void:
	if key == "返回":
		close()
		return
	code = "" if key == "清除" else code + key
	digits.text = code.rpad(3,"－")
	if code.length() == 3:
		if code == game.world.equipment.CODES[game.chapter]:
			close()
			on_code.call(code)
		else:
			code = ""
			digits.text = "密码错误"
			game.audio.at("lock",game.player.position)

func close() -> void:
	hide()
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.in_game and not game.loading_busy:
		game.player.input_enabled = true
		game.player.mouse_capture()
