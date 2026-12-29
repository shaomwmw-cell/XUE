extends Control
class_name CharacterSelectPage
## 主菜单「值班人员」页：左侧 3D 试衣间转台预览，右侧分类卡片列表，底部确认。
## 由 main.gd 创建并放入 _overlay(menu, "Character")，confirmed(id) 提交选择。

signal confirmed(id: String)
signal closed

const U = preload("res://scripts/night_ui.gd")

var preview_view: SubViewport
var preview_pivot: Node3D
var preview_cam: Camera3D
var preview_stage: Node3D
var preview_actor: CharacterActor
var preview_placeholder: Label
var preview_note: Label

var tabs: Dictionary = {}
var grid: GridContainer
var scroll: ScrollContainer
var cards: Dictionary = {}
var btn_ok: Button
var btn_back: Button
var cur_id := "default"
var filter := "all"
var built := false
var _ang := 0.0
var _hold := 0.0
var _dragging := false
var _panel: Panel
var _grid_holder: Control
var title_name: Label
var title_sub: Label
var info_src: Label
var info_lic: Label
var info_style: Label
var count_label: Label
var drag_hint: Label

func build(parent: Control) -> void:
	if built:
		return
	built = true
	_full_rect(self)
	self.theme = parent.theme
	self.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.size = Vector2(1224, 692)
	_panel.add_theme_stylebox_override("panel", U.style(Color("101c1df5"), Color("d1d7c540")))
	add_child(_panel)
	U.rect(_panel, 0, 0, 1224, 4, U.RED)
	# 标题
	U.label(_panel, "值班人员", 40, 20, 300, 48, 30)
	U.label(_panel, "选择你的人物", 1040, 24, 144, 42, 16, U.TEAL, HORIZONTAL_ALIGNMENT_RIGHT)
	U.rect(_panel, 40, 82, 1144, 1, Color("d2e9db38"))

	# ---------- 左侧 3D 预览 ----------
	var stage_box := Panel.new()
	U.put(_panel, stage_box, 36, 98, 420, 468)
	stage_box.add_theme_stylebox_override("panel", U.style(Color("081214"), Color("9fc0b83a")))
	stage_box.clip_contents = true
	var svc := SubViewportContainer.new()
	svc.stretch = true
	U.put(stage_box, svc, 0, 0, 420, 468)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_view = SubViewport.new()
	preview_view.own_world_3d = true
	preview_view.msaa_3d = Viewport.MSAA_2X
	preview_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(preview_view)
	preview_pivot = Node3D.new()
	preview_view.add_child(preview_pivot)
	_build_stage()
	svc.gui_input.connect(_on_stage_input)
	preview_placeholder = U.label(stage_box, "", 30, 180, 360, 110, 20, Color("8fa6a2"), HORIZONTAL_ALIGNMENT_CENTER)
	preview_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drag_hint = U.label(stage_box, "按住拖动 · 旋转查看", 10, 6, 240, 22, 12, Color("7b8d8a"))
	# 预览下方信息
	title_name = U.label(_panel, "", 38, 574, 300, 40, 27)
	info_style = U.label(_panel, "", 246, 580, 90, 28, 15, U.TEAL, HORIZONTAL_ALIGNMENT_LEFT)
	title_sub = U.label(_panel, "", 38, 612, 420, 24, 15, U.MUTED)
	info_src = U.label(_panel, "", 38, 636, 420, 22, 13, Color("93a19d"))
	info_lic = U.label(_panel, "", 38, 656, 420, 22, 13, Color("c9a56f"))

	# ---------- 右侧：分类 + 卡片 ----------
	var tx := 482.0
	for st in CharacterRoster.STYLES:
		var sid := str(st[0])
		var tb := U.button(_panel, str(st[1]), tx, 98, 72, 38, false, 16)
		tb.pressed.connect(_on_tab.bind(sid))
		tabs[sid] = tb
		tx += 78
	count_label = U.label(_panel, "", 1010, 98, 174, 38, 14, U.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	U.put(_panel, scroll, 478, 144, 712, 448)
	_grid_holder = Control.new()
	_grid_holder.custom_minimum_size = Vector2(696, 440)
	scroll.add_child(_grid_holder)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	U.put(_grid_holder, grid, 0, 0, 696, 440)
	_grid_holder.resized.connect(func(): grid.size = Vector2(_grid_holder.size.x, grid.size.y))

	# ---------- 底部 ----------
	U.label(_panel, "人物改变外观：第一人称低头可见身体，联机时队友会看到你的选择。", 482, 600, 712, 24, 14, U.MUTED)
	btn_back = U.button(_panel, "返回", 828, 626, 168, 52, false, 19)
	btn_back.pressed.connect(func(): _close())
	btn_ok = U.button(_panel, "设为值班人员", 1010, 626, 178, 52, true, 19)
	btn_ok.pressed.connect(_confirm)
	closed.connect(func(): visible = false)
	resized.connect(_center_panel)
	self.visible = false
	_refresh_tabs()
	_fill_grid()
	_center_panel()

func _center_panel() -> void:
	if _panel == null:
		return
	_panel.position = ((size - _panel.size) * 0.5).floor()

func _full_rect(c: Control) -> void:
	c.anchor_left = 0.0; c.anchor_top = 0.0
	c.anchor_right = 1.0; c.anchor_bottom = 1.0
	c.offset_left = 0.0; c.offset_top = 0.0
	c.offset_right = 0.0; c.offset_bottom = 0.0

func _build_stage() -> void:
	preview_stage = Node3D.new()
	preview_view.add_child(preview_stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0a1517")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8ea6a4")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	preview_stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 32, 0)
	key.light_color = Color("fff0d8")
	key.light_energy = 1.55
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 9.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	preview_stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, -150, 0)
	rim.light_color = Color("7fd8cc")
	rim.light_energy = 0.85
	preview_stage.add_child(rim)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(20, -60, 0)
	fill.light_color = Color("d7b48c")
	fill.light_energy = 0.35
	preview_stage.add_child(fill)
	# 圆形展台
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.62
	cm.bottom_radius = 0.68
	cm.height = 0.07
	cm.radial_segments = 48
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("1c2d2e")
	dm.roughness = 0.55
	dm.metallic_specular = 0.5
	disc.material_override = dm
	disc.position = Vector3(0, -0.035, 0)
	preview_stage.add_child(disc)
	# 展台外圈细环
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.60
	tm.outer_radius = 0.625
	tm.rings = 48
	tm.ring_segments = 8
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color("88c9bd")
	rm.emission_enabled = true
	rm.emission = Color("5fae9f")
	rm.emission_energy_multiplier = 0.7
	ring.material_override = rm
	ring.position = Vector3(0, 0.002, 0)
	ring.scale = Vector3(1, 1, 1)
	preview_stage.add_child(ring)
	preview_cam = Camera3D.new()
	preview_cam.fov = 30.0
	preview_cam.near = 0.05
	preview_cam.far = 40.0
	preview_stage.add_child(preview_cam)
	preview_cam.position = Vector3(0, 0.95, 4.2)
	preview_cam.look_at(Vector3(0, 0.9, 0), Vector3.UP)

func _on_stage_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
	elif ev is InputEventMouseMotion and _dragging:
		preview_pivot.rotation.y += ev.relative.x * 0.012
		_hold = 2.5

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _hold > 0.0:
		_hold -= delta
	elif _dragging == false:
		preview_pivot.rotation.y += delta * 0.55

func _refresh_tabs() -> void:
	for sid in tabs:
		var b: Button = tabs[sid]
		var active: bool = sid == filter
		for state in ["normal", "hover", "pressed", "focus"]:
			var bg := Color("1f4b47") if active else Color("0c181ad9")
			if state == "hover":
				bg = Color("2b6059") if active else Color("2b4544")
			b.add_theme_stylebox_override(state, U.style(bg, Color("88c9bd") if active else Color("aec3b251")))
		b.add_theme_color_override("font_color", U.PAPER)

func _on_tab(sid: String) -> void:
	filter = sid
	_refresh_tabs()
	_fill_grid()
	scroll.scroll_vertical = 0

func _fill_grid() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	cards.clear()
	var shown := 0
	for e in CharacterRoster.entries():
		if filter != "all" and str(e.style) != filter:
			continue
		_make_card(e)
		shown += 1
	count_label.text = "共 %d 位" % shown
	var rows := int(ceil(shown / 4.0))
	grid.size = Vector2(696, rows * 190.0)
	_grid_holder.custom_minimum_size = Vector2(696, maxf(448.0, rows * 190.0))

func _make_card(e: Dictionary) -> void:
	var id := str(e.id)
	var w := 166.0
	var h := 180.0
	var b := Button.new()
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	grid.add_child(b)
	cards[id] = b
	# 缩略图
	var tp := CharacterRoster.thumb_path(id)
	if tp != "":
		var thumb := TextureRect.new()
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.texture = load(tp) as Texture2D
		U.put(b, thumb, 8, 6, w - 16, 112)
	else:
		var glyph := U.label(b, str(e.name).substr(0, 1), 8, 6, w - 16, 104, 46, Color("4e6f6c"), HORIZONTAL_ALIGNMENT_CENTER)
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	U.label(b, str(e.name), 4, 122, w - 8, 26, 16, U.PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	U.label(b, str(e.sub), 4, 148, w - 8, 22, 12, U.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	b.pressed.connect(_select.bind(id))
	_style_card(id)

func _style_card(id: String) -> void:
	var b: Button = cards.get(id)
	if b == null:
		return
	var sel: bool = id == cur_id
	for state in ["normal", "hover", "pressed", "focus"]:
		var bg := Color("173a37") if sel else Color("0c181ad9")
		var line := Color("88c9bd") if sel else Color("aec3b251")
		if state == "hover":
			bg = Color("1f4b47") if sel else Color("213936")
			line = Color("a8ded3") if sel else Color("c3d6cd")
		elif state == "pressed":
			bg = Color("112a28")
		elif state == "focus":
			bg = bg.darkened(0.05)
		b.add_theme_stylebox_override(state, U.style(bg, line, 0, 4))

func _select(id: String) -> void:
	if id == cur_id and preview_actor != null:
		return
	cur_id = id
	for cid in cards:
		_style_card(cid)
	_show_preview()

func _show_preview() -> void:
	var e := CharacterRoster.find(cur_id)
	if e.is_empty():
		return
	title_name.text = str(e.name)
	title_sub.text = str(e.sub)
	info_style.text = "［" + CharacterRoster.style_label(str(e.style)) + "］"
	var model_info := CharacterRoster.find(CharacterRoster.model_id(cur_id))
	info_src.text = "来源：" + str(model_info.src)
	info_lic.text = "许可：" + str(model_info.license)
	if preview_actor != null and is_instance_valid(preview_actor):
		preview_actor.queue_free()
		preview_actor = null
	var has_model := cur_id == CharacterRoster.DEFAULT_ID or str(e.get("file", "")) != ""
	if not has_model:
		preview_placeholder.text = "游戏原生外观\n白大褂 · 第一人称手臂与身体"
		preview_placeholder.visible = true
		if drag_hint != null:
			drag_hint.visible = false
		preview_pivot.rotation.y = 0.0
		return
	preview_placeholder.text = "模型加载中…"
	preview_placeholder.visible = true
	if drag_hint != null:
		drag_hint.visible = true
	preview_actor = CharacterActor.new()
	preview_pivot.add_child(preview_actor)
	var ok := preview_actor.setup(cur_id)
	if not ok:
		preview_actor.queue_free()
		preview_actor = null
		preview_placeholder.text = "模型无法加载"
		return
	preview_placeholder.visible = false
	preview_actor.set_motion(false)
	preview_pivot.rotation.y = PI - 0.35
	_hold = 2.0
	# 相机按身高取景
	var hh: float = float(e.get("h", 1.7))
	var cy: float = hh * 0.52
	var dist: float = (hh * 0.56 + 0.22) / tan(deg_to_rad(preview_cam.fov * 0.5))
	preview_cam.position = Vector3(0, cy + 0.06, dist)
	preview_cam.look_at(Vector3(0, cy, 0), Vector3.UP)

func open(id: String) -> void:
	cur_id = id if not CharacterRoster.find(id).is_empty() else CharacterRoster.DEFAULT_ID
	filter = "all"
	_refresh_tabs()
	_fill_grid()
	for cid in cards:
		_style_card(cid)
	_show_preview()
	visible = true

func _confirm() -> void:
	confirmed.emit(cur_id)
	_close()

func _close() -> void:
	closed.emit()
	if preview_actor != null and is_instance_valid(preview_actor):
		preview_actor.queue_free()
		preview_actor = null
