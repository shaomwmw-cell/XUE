extends Control

## 主菜单动态氛围层（1.34）。由 main.gd 创建为 Menu 的子节点，插在背景图与按钮层之间。
## 纯粹的组合层：向上只通过 typed signal 通信，不持有游戏状态、不读父节点。
## 生命周期随菜单显隐；静态背景模式下关闭 _process，仅保留按压反馈接线。

signal silhouette_shown(kind: String, duration: float)
## 长时间停留首页触发的隐藏恐怖事件；text 交给上层显示字幕。
signal hidden_event_triggered(text: String)
## 任意菜单按钮按下；上层接音效，本层负责轻微震动。
signal press_feedback()

const VS = preload("res://scripts/visual_settings.gd")

const DUST_COUNT := 36
const STAND_MIN := 5.0
const STAND_MAX := 10.0
const CROSS_MIN := 3.0
const CROSS_MAX := 5.0
const GAP_MIN := 12.0
const GAP_MAX := 22.0
const HIDDEN_DWELL := 45.0
const CAMERA_DRIFT := 3.0
const HAPTIC_MS := 12

var static_background := false
var dust: Control
var figure: Control
var event_log: Array[String] = []

var _rng := RandomNumberGenerator.new()
var _dust_pos: Array[Vector2] = []
var _dust_phase: Array[float] = []
var _t := 0.0
var _dwell := 0.0
var _hidden_fired := false
var _gap := 8.0
var _figure_active := false
var _figure_kind := ""
var _figure_left := 0.0
var _figure_duration := 0.0
var _figure_x := 0.0
var _hidden_flash := 0.0
var _buttons: Array[Button] = []

func setup(width: float, height: float) -> void:
	size = Vector2(width, height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_dust_pos.clear()
	_dust_phase.clear()
	for i in DUST_COUNT:
		_dust_pos.append(Vector2(_rng.randf(), _rng.randf()))
		_dust_phase.append(_rng.randf() * TAU)
	dust = Control.new()
	dust.name = "Dust"
	dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dust.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	dust.size = size
	dust.draw.connect(_draw_dust)
	add_child(dust)
	figure = Control.new()
	figure.name = "Figure"
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	figure.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	figure.size = size
	figure.draw.connect(_draw_figure)
	add_child(figure)
	visibility_changed.connect(_on_visibility)

func resize(width: float, height: float) -> void:
	size = Vector2(width, height)
	if dust != null: dust.size = size
	if figure != null: figure.size = size

## 低性能手机的静态背景选项：关掉时间推进与人影/浮尘绘制。
func set_static_background(on: bool) -> void:
	static_background = on
	if dust != null: dust.visible = not on
	if figure != null: figure.visible = not on
	if on:
		position = Vector2.ZERO
		_figure_active = false
		_hidden_flash = 0.0
	set_process(not on and is_visible_in_tree())

## 任何菜单交互都重置停留计时，避免误触隐藏事件。
func note_activity() -> void:
	_dwell = 0.0
	_hidden_fired = false

## 给菜单下所有按钮接按压反馈；重复调用不会重复连接。
func wire_press(root: Control) -> void:
	_buttons.clear()
	for node in root.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null: continue
		if not b.button_down.is_connected(_on_press):
			b.button_down.connect(_on_press)
		_buttons.append(b)

func _on_press() -> void:
	note_activity()
	VS.haptic(HAPTIC_MS)
	press_feedback.emit()

func _on_visibility() -> void:
	set_process(not static_background and is_visible_in_tree())

func _process(delta: float) -> void:
	advance(delta)

## 可手动推进的确定性逻辑，headless 测试直接调用。
func advance(delta: float) -> void:
	if static_background or delta <= 0.0: return
	_t += delta
	_dwell += delta
	position = Vector2(sin(_t * 0.17) * CAMERA_DRIFT, cos(_t * 0.11) * CAMERA_DRIFT * 0.6)
	for i in _dust_pos.size():
		var p: Vector2 = _dust_pos[i]
		p.x += delta * (0.0035 + 0.0015 * sin(_t * 0.3 + _dust_phase[i]))
		p.y -= delta * 0.0022
		if p.x > 1.02: p.x -= 1.04
		if p.y < -0.02: p.y += 1.04
		_dust_pos[i] = p
	if _figure_active:
		_figure_left -= delta
		if _figure_kind == "cross":
			_figure_x += delta / maxf(0.1, _figure_duration) * 1.35
		if _figure_left <= 0.0: _figure_active = false
	else:
		_gap -= delta
		if _gap <= 0.0: _start_figure()
	if _hidden_flash > 0.0: _hidden_flash = maxf(0.0, _hidden_flash - delta)
	if not _hidden_fired and _dwell >= HIDDEN_DWELL:
		_hidden_fired = true
		_hidden_flash = 1.0
		hidden_event_triggered.emit("走廊尽头，有人一直站在那里。")
	if dust != null: dust.queue_redraw()
	if figure != null: figure.queue_redraw()

func _start_figure() -> void:
	_figure_kind = "cross" if _rng.randf() < 0.45 else "stand"
	_figure_duration = _rng.randf_range(CROSS_MIN, CROSS_MAX) if _figure_kind == "cross" else _rng.randf_range(STAND_MIN, STAND_MAX)
	_figure_left = _figure_duration
	_figure_x = -0.15 if _figure_kind == "cross" else _rng.randf_range(0.68, 0.86)
	_figure_active = true
	_gap = _rng.randf_range(GAP_MIN, GAP_MAX)
	event_log.append(_figure_kind)
	silhouette_shown.emit(_figure_kind, _figure_duration)

func _draw_dust() -> void:
	if dust == null: return
	var s: Vector2 = dust.size
	for i in _dust_pos.size():
		var p: Vector2 = _dust_pos[i]
		var a: float = 0.05 + 0.09 * (0.5 + 0.5 * sin(_t * 0.8 + _dust_phase[i]))
		dust.draw_circle(Vector2(p.x * s.x, p.y * s.y), 1.1 + 0.9 * sin(_dust_phase[i]) * sin(_dust_phase[i]), Color(0.78, 0.86, 0.83, a))

func _draw_figure() -> void:
	if figure == null: return
	var s: Vector2 = figure.size
	var base: float = s.y * 0.72
	if _hidden_flash > 0.0:
		_draw_silhouette(figure, s.x * 0.5, base, 3.2, 0.34 * _hidden_flash)
		figure.draw_rect(Rect2(0, 0, s.x, s.y), Color(0.24, 0.02, 0.02, 0.18 * _hidden_flash))
		return
	if not _figure_active: return
	var fade: float = clampf(minf(_figure_left, _figure_duration - _figure_left) / 0.9, 0.0, 1.0)
	var alpha: float = 0.30 * fade if _figure_kind == "cross" else 0.19 * fade
	_draw_silhouette(figure, _figure_x * s.x, base, 1.0 if _figure_kind == "cross" else 0.78, alpha)

func _draw_silhouette(c: Control, cx: float, cy: float, sc: float, alpha: float) -> void:
	var col := Color(0.015, 0.035, 0.042, alpha)
	c.draw_circle(Vector2(cx, cy - 92.0 * sc), 13.0 * sc, col)
	var body := PackedVector2Array([
		Vector2(cx - 15.0 * sc, cy - 78.0 * sc), Vector2(cx + 15.0 * sc, cy - 78.0 * sc),
		Vector2(cx + 19.0 * sc, cy - 20.0 * sc), Vector2(cx + 12.0 * sc, cy),
		Vector2(cx - 12.0 * sc, cy), Vector2(cx - 19.0 * sc, cy - 20.0 * sc)])
	c.draw_colored_polygon(body, col)
