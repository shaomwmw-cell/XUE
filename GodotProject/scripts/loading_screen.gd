extends Control

# 序章加载画面：1993 市立二院夜班值班登记表。
# 心电图波形、老式监控扫描线、闪烁灯管与真实阶段进度条。
# 由 main.gd 在「开始夜班」到世界构建完成之间显示；不参与 APK 层启动器。

const U = preload("res://scripts/night_ui.gd")

const SPEED: float = 1.10          # 进度条追赶速度（每秒比例）

var mobile := false
var started_ms := 0
var last_second := -1
var active: bool = false
var clock: float = 0.0
var shown: float = 0.0
var target: float = 0.0

var veil: Control
var backdrop: ColorRect
var center: CenterContainer
var paper: Panel
var ecg: Control
var bar: Control
var stage_label: Label
var pct_label: Label
var hint: Label
var place_label: Label


func _ready() -> void:
	# CanvasLayer 下 Control 的锚点行为不可靠，全部手动定位铺满视口。
	var vp: Vector2 = get_viewport_rect().size
	var ph: bool = preload("res://scripts/touch_deck.gd").wanted()
	mobile = ph
	var W: float = 700.0 if ph else 620.0
	var H: float = 364.0 if ph else 306.0
	var pad: float = 46.0
	var inner: float = W - pad * 2.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.031, 0.043, 0.043, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	backdrop = bg
	veil = Control.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.draw.connect(_draw_veil)
	add_child(veil)
	var cc := CenterContainer.new()
	add_child(cc)
	center = cc
	_fit(vp)
	if ph:veil.hide()
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(W, 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	cc.add_child(vb)
	paper = U.panel(vb, 0, 0, W, H, Color("101f21") if ph else Color("e6ddc5"))
	paper.custom_minimum_size = Vector2(W, H)
	U.rect(paper, 0, 0, 5 if ph else 8, H, U.TEAL if ph else Color("8e3027"))
	U.icon(paper, "cross", pad, 30 if not ph else 34, U.TEAL if ph else U.RED)
	U.label(paper, "夜班值班登记表", 84, 18 if not ph else 22, 360, 52, 25 if not ph else 30, U.PAPER if ph else U.INK)
	U.label(paper, "市立第二医院  ·  1993", W - 304, 24 if not ph else 28, 258, 44, 15 if not ph else 18, U.MUTED if ph else Color("706350"), HORIZONTAL_ALIGNMENT_RIGHT)
	U.rect(paper, pad, 86 if ph else 80, inner, 2, Color("354c4d") if ph else Color("8e3027"))
	place_label = U.label(paper, "门诊楼  /  农历七月十四  /  03:00", pad, 94 if ph else 88, inner, 34 if ph else 30, 19 if ph else 15, U.MUTED if ph else Color("706350"))
	ecg = Control.new()
	U.put(paper, ecg, pad, 140 if ph else 124, inner, 104 if ph else 92)
	ecg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ecg.draw.connect(_draw_ecg)
	U.rect(paper, pad, 252 if ph else 220, inner, 1, Color("89795e80"))
	stage_label = U.label(paper, "正在核对值班表…", pad, 262 if ph else 228, inner - 120.0, 36 if ph else 30, 21 if ph else 16, U.PAPER if ph else U.INK)
	pct_label = U.label(paper, "000%", W - pad - 120.0, 262 if ph else 228, 120, 36 if ph else 30, 22 if ph else 16, U.TEAL if ph else U.RED, HORIZONTAL_ALIGNMENT_RIGHT)
	bar = Control.new()
	U.put(paper, bar, pad, 312 if ph else 266, inner, 14 if ph else 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar)
	hint = U.label(vb, "请勿独自查房  ·  首次进入会慢一些，请稍候" if ph else "请勿独自查房", 0, 0, W, 34, 18 if ph else 14, Color(0.62, 0.60, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	hint.custom_minimum_size = Vector2(W, 34 if ph else 30)
	hide()
	get_viewport().size_changed.connect(_on_resize)


func _fit(vp: Vector2) -> void:
	position = Vector2.ZERO
	size = vp
	if backdrop != null:
		backdrop.position = Vector2.ZERO
		backdrop.size = vp
	if veil != null:
		veil.position = Vector2.ZERO
		veil.size = vp
	if center != null:
		center.position = Vector2.ZERO
		center.size = vp


func _on_resize() -> void:
	_fit(get_viewport_rect().size)


func begin() -> void:
	if active: return
	active = true
	clock = 0.0
	started_ms=Time.get_ticks_msec()
	last_second=-1
	shown = 0.0
	target = 0.0
	# On slow phones the first loading step can outlast the fade: cover the HUD immediately.
	modulate = Color.WHITE if mobile else Color(1,1,1,0)
	show()
	if not mobile:
		var tw: Tween = create_tween()
		tw.tween_property(self, "modulate:a", 1.0, 0.18)
	stage(0.06, "正在核对值班表…")


func set_place(building: String) -> void:
	# 加载屏副标题按章节显示所在楼栋
	if place_label != null: place_label.text = building + "  /  农历七月十四  /  03:00"

func stage(p: float, text: String) -> void:
	target = maxf(target, clampf(p, 0.0, 1.0))
	if mobile:
		shown=target
		pct_label.text="%d%%"%roundi(shown*100)
		bar.queue_redraw()
	if stage_label != null: stage_label.text = text


func finish() -> void:
	if not active: return
	stage(1.0, "03:00  ·  交接班完成")
	var guard: float = 0.0
	while shown < 0.999 and guard < 1.6:
		await get_tree().process_frame
		guard += 0.016
	var tw: Tween = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.22)
	await tw.finished
	hide()
	active = false


func _process(delta: float) -> void:
	if not active: return
	clock += delta
	if mobile:
		var sec:=floori(float(Time.get_ticks_msec()-started_ms)/1000.0)
		if sec!=last_second:
			last_second=sec
			hint.text="已用 %d 秒    ·    滑动移动，轻点调查物品"%sec
		return
	shown = minf(target, shown + delta * SPEED)
	if pct_label != null: pct_label.text = "%03d%%" % int(round(shown * 100.0))
	veil.queue_redraw()
	ecg.queue_redraw()
	bar.queue_redraw()


func _draw_veil() -> void:
	var s: Vector2 = veil.size
	# 老式监控的循环扫描线
	var y: float = fposmod(clock * 52.0, s.y + 140.0) - 70.0
	veil.draw_rect(Rect2(0, y, s.x, 2.0), Color(0.58, 0.78, 0.72, 0.055))
	veil.draw_rect(Rect2(0, y + 2.0, s.x, 12.0), Color(0.58, 0.78, 0.72, 0.018))
	# 走廊灯管：轻微频闪
	var flicker: float = 0.80 + 0.14 * sin(clock * 7.3)
	if sin(clock * 29.0) > 0.982: flicker -= 0.35
	veil.draw_rect(Rect2(s.x * 0.5 - 200.0, 0, 400.0, 3.0), Color(0.94, 0.87, 0.71, 0.34 * maxf(flicker, 0.0)))
	# 确定性噪点，避免每帧随机数造成闪烁噪声
	var frame: float = floor(clock * 9.0)
	for i in range(70):
		var a: float = absf(sin(float(i) * 12.9898 + frame * 7.13) * 43758.5453)
		var b: float = absf(sin(float(i) * 78.233 + frame * 3.71) * 24634.6345)
		var px: float = fposmod(a, 1.0) * s.x
		var py: float = fposmod(b, 1.0) * s.y
		veil.draw_rect(Rect2(px, py, 1.5, 1.5), Color(0.80, 0.84, 0.78, 0.045))


func _draw_ecg() -> void:
	var s: Vector2 = ecg.size
	var mid: float = s.y * 0.5
	if mobile:
		# Static monitor trace: no per-frame allocations or full-screen noise pass.
		for x in range(0, int(s.x), 24):ecg.draw_line(Vector2(x,2),Vector2(x,s.y-2),Color("29403f"),1)
		for y in range(4, int(s.y), 24):ecg.draw_line(Vector2(0,y),Vector2(s.x,y),Color("29403f"),1)
		var trace:=PackedVector2Array()
		for i in 4:
			for p:Vector2 in [Vector2(0,0),Vector2(0.20,0),Vector2(0.24,-0.10),Vector2(0.30,0),Vector2(0.40,0),Vector2(0.43,0.12),Vector2(0.46,-0.77),Vector2(0.49,0.36),Vector2(0.53,0),Vector2(0.68,0),Vector2(0.74,-0.16),Vector2(0.81,0),Vector2(1,0)]:
				trace.append(Vector2((i+p.x)*s.x/4,mid+p.y*mid))
		ecg.draw_polyline(trace,U.TEAL,2,true)
		return
	ecg.draw_line(Vector2(0, mid), Vector2(s.x, mid), Color("b3a888"), 1.0)
	var pts := PackedVector2Array()
	var phase: float = clock * 62.0
	var i: int = 0
	while i <= int(s.x):
		var x: float = float(i)
		var u: float = fposmod(x + phase, 160.0) / 160.0
		var v: float = 0.0
		if u < 0.10: v = 0.0
		elif u < 0.15: v = -0.10
		elif u < 0.19: v = 0.86
		elif u < 0.23: v = -0.40
		elif u < 0.29: v = 0.12
		elif u < 0.40: v = 0.0
		else: v = 0.055 * sin(u * TAU * 2.0)
		pts.append(Vector2(x, mid - v * s.y * 0.42))
		i += 2
	ecg.draw_polyline(pts, Color("a33229"), 2.0, true)
	var hx: float = fposmod(clock * 200.0, s.x)
	ecg.draw_line(Vector2(hx, 0), Vector2(hx, s.y), Color(0.98, 0.93, 0.78, 0.28), 1.0)


func _draw_bar() -> void:
	var w: float = bar.size.x
	var h: float = bar.size.y
	bar.draw_rect(Rect2(0, 0, w, h), Color("354c4d") if mobile else Color("b9ae93"))
	bar.draw_rect(Rect2(0, 0, w * clampf(shown, 0.0, 1.0), h), U.TEAL if mobile else Color("a33229"))
	for i in range(1, 10):
		var x: float = w * float(i) / 10.0
		bar.draw_line(Vector2(x, 0), Vector2(x, h), Color(0.91, 0.87, 0.76, 0.45), 1.0)
