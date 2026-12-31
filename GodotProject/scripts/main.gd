extends Node2D

const Chapter1World = preload("res://scripts/chapter1_world.gd")
const Chapter2World = preload("res://scripts/chapter2_world.gd")
const PlayerController = preload("res://scripts/player.gd")
const AudioGen = preload("res://scripts/audio_gen.gd")
const VS = preload("res://scripts/visual_settings.gd")
const MenuAmbience = preload("res://scripts/menu_ambience.gd")
const UpdateChecker = preload("res://scripts/update_checker.gd")

const Deck=preload("res://scripts/touch_deck.gd")
const LoadingScreen=preload("res://scripts/loading_screen.gd")
const Narration=preload("res://scripts/narration.gd")
var phone:=Deck.wanted()
var loading_layer: CanvasLayer
var loading: Control
var loading_busy: bool = false
var deck:Control
var flash_button: Button
var world_root: Node3D
var hud: CanvasLayer
var menu: Control
var doc_panel: Control
var doc_title: Label
var doc_body: RichTextLabel
var prompt_label: Label
var subtitle: Label
var flash_rect: ColorRect
var scare_face: TextureRect
var scare_shade: ColorRect
var face_tween: Tween
var last_face_ms: int = -100000
var face_textures: Array = []
var face_index: int = -1
var clue_label: Label
var chapter_label: Label
var watch:=preload("res://scripts/patrol_hud.gd").new()
var settings_panel: Control
var multiplayer_panel: Control
var journal_panel: Control
var ui_frame: Control
var menu_frame: Control
var menu_bg: TextureRect
var vs_speed: OptionButton
var net: Node
var remote_players: Dictionary = {}
var net_remote_event: bool = false
var played_scares := {}
# 1.29 P0-04：房主分配的共享异象编号（eid）、开始时间与剩余阶段。
var haunt_eid := 0
var active_haunts: Dictionary = {}
var shift := preload("res://scripts/night_shift.gd").new()
var pending_stations: Array[int] = []
var pending_scares: Array[Dictionary] = []
var deferred_face := ""
var pose_timer: float = 0.0
var perf_t: float = 0.0
var room_label: Label
var room_input: LineEdit
var room_status: Label
var room_start: Button
var previous_room := ""
var previous_mode := ""
var direct_input: LineEdit
var direct_hint: Label
var lobby_panel: Control
var lobby_code: Label
var lobby_hint: Label
var lobby_status: Label
var lobby_start: Button
var lobby_slots: Array = []
# 1.15 联机：大厅章节选择、附近房间列表、中途加入与状态对齐缓冲、远端插值目标。
var lobby_ch_btn: Button
var lobby_ch: int = 0
var _scan_btns: Array = []
var _net_rooms: Array = []
var _net_pending_join: Dictionary = {}
var _net_pending_state: Dictionary = {}
var remote_targets: Dictionary = {}
var _overlays: Array = []
var _last_vp: Vector2 = Vector2.ZERO
var chapter_panel: Control
var chapter_note: Label
var character_thumb: TextureRect
var character_name: Label
var pending_chapter := -1
var pause_help: Button
var has_save: bool = false
var _pending_restore: Dictionary = {}
var _save_accum: float = 0.0
const SAVE_PATH := "user://nightward_save.json"
const SAVE_VERSION := 1
var perf_frames: Array = []
var perf_acc: float = 0.0
var worlds: Dictionary = {}
var phone_sens: HSlider
var phone_fov: HSlider
var phone_sens_val: Label
var phone_fov_val: Label
var phone_invert: Button
var phone_left: Button
var phone_vibe: Button
var phone_scroll: ScrollContainer
# 1.34 动态主菜单：组合层 + 静态背景开关（手机/桌面各一份）。
var menu_ambience: MenuAmbience
var phone_static_check: Button
var menu_static_check: CheckButton
# 1.34.1：旧版本启动时的更新公告（双源检测，仅在主菜单弹一次）。
var update_panel: Control
var update_caption: Label
var update_notes: Label
var update_checker: UpdateChecker


var audio: AudioGen
var world
var chapter := 0
var hands_rect: TextureRect = null
var player: PlayerController
var in_game: bool = false
var journal_entries: Array = []

func _full(c: Control) -> void:
	c.anchor_left = 0.0; c.anchor_top = 0.0
	c.anchor_right = 1.0; c.anchor_bottom = 1.0
	c.offset_left = 0.0; c.offset_top = 0.0
	c.offset_right = 0.0; c.offset_bottom = 0.0

func _safe_rect(vp: Vector2) -> Rect2:
	# 挖孔屏 / 圆角 / 手势条安全区：把 1280×720 的 UI 画框放进可用区域（仅在手机端生效）。
	var full := Rect2(Vector2.ZERO, vp)
	if not phone:
		return full
	var ws := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if ws.x <= 0 or ws.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return full
	if safe.position == Vector2i.ZERO and safe.size.x >= ws.x and safe.size.y >= ws.y:
		return full
	var sx := vp.x / float(ws.x)
	var sy := vp.y / float(ws.y)
	var r := Rect2(Vector2(safe.position.x * sx, safe.position.y * sy), Vector2(safe.size.x * sx, safe.size.y * sy))
	if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > vp.x + 0.5 or r.end.y > vp.y + 0.5:
		return full
	return r

func _layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp == _last_vp: return
	_last_vp = vp
	var safe := _safe_rect(vp)
	var off := Vector2(roundf(safe.position.x + (safe.size.x - 1280.0) * 0.5),
		roundf(safe.position.y + (safe.size.y - 720.0) * 0.5))
	off.x = clampf(off.x, 0.0, maxf(0.0, vp.x - 1280.0))
	off.y = clampf(off.y, 0.0, maxf(0.0, vp.y - 720.0))
	if menu != null:
		menu.size = vp
		if menu_frame != null: menu_frame.position = off
		if menu_bg != null: menu_bg.size = vp
		if menu_ambience != null: menu_ambience.resize(vp.x, vp.y)
	if ui_frame != null: ui_frame.position = off
	for sc in _overlays:
		if is_instance_valid(sc):
			sc.size = vp
			for ch in sc.get_children():
				if ch is ColorRect:
					ch.size = vp
				elif ch is Panel:
					ch.position = Vector2(roundf(safe.position.x + (safe.size.x - ch.size.x) * 0.5),
						roundf(safe.position.y + (safe.size.y - ch.size.y) * 0.5))
	if stress_vignette != null: stress_vignette.size = vp
	if flash_rect != null: flash_rect.size = vp
	if scare_shade != null: scare_shade.size = vp
	if scare_face != null:
		scare_face.size = vp
		scare_face.pivot_offset = vp * 0.5

func _ready() -> void:
	world_root = $WorldRoot
	hud = $HUD
	menu = $Menu
	audio = AudioGen.new()
	add_child(audio)
	_build_menu()
	_build_lobby()
	_build_hud()
	shift.setup(self)
	# 分享版以菜单为首场景，_ready 期间根节点仍在添加子节点。
	# 等根节点完成入树再创建 /root/NetSession，避免未挂载的孤立会话。
	_init_net.call_deferred()
	# 最上层加载画面，盖住菜单、HUD 与突脸层。
	loading_layer=CanvasLayer.new()
	loading_layer.layer=100
	add_child(loading_layer)
	loading=LoadingScreen.new()
	loading_layer.add_child(loading)

	menu.visible = true
	hud.visible = false
	VS.load_cfg()
	VS.apply(self)
	menu_ambience.wire_press(menu)
	menu_ambience.set_static_background(VS.static_background)
	_layout()
	get_viewport().size_changed.connect(_layout)
	_refresh_continue()
	_start_update_check()
	if phone:
		get_tree().quit_on_go_back=false

func _notification(what:int)->void:
	if not phone or not is_node_ready():return
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		if in_game:
			_save_now()
			deck.release_all()
			if not pause_panel.visible:_pause()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if loading_busy:return
		if not in_game:
			if chapter_panel.visible:chapter_panel.hide()
			elif character_panel.visible:character_page._close()
			elif settings_panel.visible:settings_panel.hide()
			elif lobby_panel.visible:_leave_room()
			elif multiplayer_panel.visible:multiplayer_panel.hide()
			else:get_tree().quit()
		elif doc_panel.visible:_close_doc()
		elif journal_panel.visible:_close_journal()
		elif pause_panel.visible:_resume()
		else:_pause()

# ========================= 原生菜单（代码绘制，无html/css） =========================
const U=preload("res://scripts/night_ui.gd")
var pause_panel:Control
var ambient_choice:=true
var subtitle_tween:Tween
var subtitle_bg:Panel
# 1.12 旁白语音：文档面板打开时先排队，收起后再读；narrated_ids 供验收脚本检查。
var _narrate_queue:Array[String]=[]
var narrated_ids:Array[String]=[]
# 1.14：紧张值暗角、章节过场与跨章带走的线索/时间。
var stress_vignette:TextureRect
var _transitioning:=false
var _carry_journal:Array=[]
var _carry_time:float=-1.0
var focus_ring:Control
var prompt_bg:Panel
var flash_icon:Control
var screen_font:=U.face()
var title_font:=U.face(true)
var current_session:=0
var last_room_cell:=Vector2i(-1,-1)
var settings_sfx:Button
var settings_amb:Button
var sound_slider:HSlider
var quality:OptionButton
var vs_fps:OptionButton
var vs_shadow:OptionButton
var vs_fx:OptionButton
var start_button:Button
# 1.18：人物选择（花名册）
var character_panel:Control
var character_page:CharacterSelectPage
var char_button:Button
var remote_actors:Dictionary = {}

func _build_menu() -> void:
	# Menu 的父级是 Node2D，不能用相反锚点 + 最小尺寸居中。
	menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	menu.position=Vector2.ZERO
	menu.size=get_viewport_rect().size
	var theme:=Theme.new()
	var cn:=preload("res://assets/fonts/simhei.ttf")
	screen_font.fallbacks=[cn]
	title_font.fallbacks=[cn]
	theme.default_font=screen_font
	theme.default_font_size=18
	menu.theme=theme
	var bg:=TextureRect.new()
	bg.texture=preload("res://assets/night_shift.res")
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	var film:=ShaderMaterial.new()
	film.shader=preload("res://scripts/title.gdshader")
	bg.material=film
	bg.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	menu_bg=bg
	U.put(menu,bg,0,0,menu.size.x,menu.size.y)
	var mf:=Control.new()
	mf.name="Frame"
	mf.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(menu,mf,0,0,1280,720)
	menu_frame=mf
	U.icon(mf,"cross",80,50 if phone else 54,Color("c95143"))
	U.label(mf,"市 立 第 二 医 院",118,45 if phone else 49,270,36,21 if phone else 17)
	U.rect(mf,290,54,1,22,Color("d7d4bc66"))
	U.label(mf,"1993  /  07  /  14",314,45 if phone else 49,240,36,18 if phone else 14,U.MUTED)
	var title:=U.label(mf,str(ProjectSettings.get_setting("application/config/name")),70,98,470,130,107)
	title.add_theme_font_override("font",title_font)
	title.add_theme_constant_override("outline_size",2)
	title.add_theme_color_override("font_outline_color",U.PAPER)
	var seal:=U.panel(mf,409,114,39,112,Color("9f2b22"))
	seal.rotation_degrees=3
	var stamp:=U.label(seal,"值\n班\n录",0,0,39,112,22,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	stamp.add_theme_font_override("font",title_font)
	U.rect(mf,84,250,56,2,Color("d65340"))
	U.label(mf,"N I G H T   S H I F T     /     0 3 : 0 0",156,230,380,40,19 if phone else 15,Color("d5b698"))
	U.label(mf,"凌晨三点，正门被铁链锁死。\n只有那盏白灯笼，还在往前飘。",84,272,520,84,23 if phone else 20,Color("d0d4c9"))
	start_button = U.button(mf, "开始夜班", 84, 378, 386, 76, true, 25)
	start_button.name = "Start"
	U.icon(start_button, "play", 21, 26)
	U.icon(start_button, "arrow", 340, 26)
	start_button.pressed.connect(_start_or_continue)
	var multi := U.button(mf, "多人联机", 84, 466, 386, 70, false, 23)
	multi.name = "Multi"
	U.icon(multi, "pulse", 21, 23, U.TEAL)
	U.icon(multi, "arrow", 340, 23, U.TEAL)
	multi.pressed.connect(_open_multiplayer)
	var chapters := U.button(mf, "章节选择", 84, 548, 187, 64, false, 21)
	chapters.name = "Chapters"
	chapters.pressed.connect(_open_chapters)
	var config := U.button(mf, "游戏设置", 283, 548, 187, 64, false, 21)
	config.name = "Config"
	config.pressed.connect(_open_settings)
	U.rect(mf,84,638 if phone else 637,1112,1,Color("e4ead136"))
	U.icon(mf,"audio",84,662 if phone else 657,U.MUTED)
	U.label(mf,"建议佩戴耳机",119,656 if phone else 652,350,36,18 if phone else 15,U.MUTED)
	chapter_panel = _overlay(menu, "Chapters")
	chapter_panel.visibility_changed.connect(_menu_focus)
	var chapter_box := _dialog(chapter_panel, "章节选择", "单人夜班", 580, 448)
	for idx in 2:
		var entry := U.button(chapter_box, ["序章    /    门诊楼", "第一章    /    住院楼"][idx], 40, 116 + idx * 84, 500, 72, false, 23)
		U.icon(entry, "book", 22, 24, U.TEAL)
		U.icon(entry, "arrow", 454, 24)
		entry.pressed.connect(_select_chapter.bind(idx))
	chapter_note = U.label(chapter_box, "", 40, 286, 500, 48, 18, U.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	U.button(chapter_box, "返回", 40, 352, 500, 60).pressed.connect(chapter_panel.hide)
	settings_panel=_overlay(menu,"Settings")
	settings_panel.visibility_changed.connect(_menu_focus)
	if phone:
		_build_phone_settings()
	else:
		_build_desktop_settings()
	multiplayer_panel=_overlay(menu,"Multiplayer")
	multiplayer_panel.visibility_changed.connect(_menu_focus)
	_multiplayer_ui()
	# 1.18 值班人员选择页（主菜单右侧入口）
	var intensity_button := U.button(mf,"异象频率 · 标准",539,548,230,64,false,19)
	intensity_button.name = "Intensity"
	intensity_button.pressed.connect(func():
		shift.intensity = (shift.intensity + 1) % 3
		intensity_button.text = "异象频率 · " + ["仅剧情","标准","密集"][shift.intensity]
	)
	U.put(mf,solo_stage,840,41,394,466)
	solo_stage.setup(1)
	char_button = U.button(mf, "", 878, 514, 318, 98)
	character_thumb = TextureRect.new()
	character_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	character_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	character_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	U.put(char_button, character_thumb, 8, 6, 86, 86)
	U.rect(char_button, 100, 18, 1, 62, Color("aec3b251"))
	U.label(char_button, "更换值班人员", 118, 13, 160, 27, 16, U.TEAL)
	character_name = U.label(char_button, "", 118, 42, 164, 38, 20)
	U.icon(char_button, "arrow", 280, 37)
	char_button.name="Character"
	char_button.pressed.connect(_open_characters)
	character_panel=_overlay(menu,"Character")
	character_panel.visibility_changed.connect(_menu_focus)
	character_page=CharacterSelectPage.new()
	character_page.name="Page"
	character_panel.add_child(character_page)
	character_page.build(character_panel)
	character_page.confirmed.connect(_on_character_confirmed)
	character_page.closed.connect(_on_character_closed)
	_refresh_char_button()
	# 1.34：动态氛围层插在背景图与按钮层之间，MOUSE_FILTER_IGNORE，不改任何按钮坐标。
	menu_ambience = MenuAmbience.new()
	menu_ambience.name = "Ambience"
	menu.add_child(menu_ambience)
	menu_ambience.setup(menu.size.x, menu.size.y)
	menu.move_child(menu_ambience, menu_bg.get_index() + 1)
	menu_ambience.hidden_event_triggered.connect(_on_menu_hidden_event)
	menu_ambience.press_feedback.connect(Callable(audio, "switch_click"))
	_build_update_panel()

## 首页长时间停留的隐藏事件：只补音效与震动，视觉由氛围层自己绘制。
func _on_menu_hidden_event(_text: String) -> void:
	audio.scare_cue("sc_whisper1", 0.75)
	audio.scare_cue("sc_stinger1", 0.55)
	VS.haptic(45)

## 1.34.1：更新公告面板沿用统一 dialog 样式，不改动任何主菜单按钮坐标。
func _build_update_panel() -> void:
	update_panel = _overlay(menu, "Update")
	update_panel.visibility_changed.connect(_menu_focus)
	var box := _dialog(update_panel, "发现新版本", "版本公告", 720, 520)
	update_caption = U.label(box, "", 40, 110, 640, 40, 19, U.TEAL)
	update_notes = U.label(box, "", 40, 158, 640, 266, 18, U.PAPER)
	update_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_notes.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	U.label(box, "更新后无需卸载旧版本，覆盖安装即可保留自动存档。", 40, 420, 640, 26, 14, U.MUTED)
	U.button(box, "稍后", 40, 450, 220, 52, false, 20).pressed.connect(update_panel.hide)
	U.button(box, "前往更新", 460, 450, 220, 52, true, 20).pressed.connect(_on_update_open)

func _start_update_check() -> void:
	if update_checker != null: return
	var local_ver := str(ProjectSettings.get_setting("application/config/version", "1.34"))
	update_checker = UpdateChecker.new()
	update_checker.name = "UpdateChecker"
	add_child(update_checker)
	update_checker.update_found.connect(_on_update_found)
	update_checker.start(local_ver)

func _on_update_found(version: String, notes: String, url: String) -> void:
	if update_panel == null or not menu.visible or in_game: return
	update_caption.text = "当前版本 %s   →   新版本 %s" % [
		str(ProjectSettings.get_setting("application/config/version", "1.34")), version]
	var text := notes.strip_edges()
	if text.length() > 420:
		text = text.substr(0, 420) + "…（完整说明见下载页）"
	update_notes.text = text
	update_panel.set_meta("update_url", url)
	update_panel.show()
	_menu_focus()

func _on_update_open() -> void:
	if update_panel == null: return
	var url := str(update_panel.get_meta("update_url", UpdateChecker.PGYER_PAGE))
	OS.shell_open(url)

func _build_desktop_settings() -> void:
	var box:=_dialog(settings_panel,"游戏设置","夜班配置",610,690)
	settings_sfx=CheckButton.new()
	settings_sfx.text="脚步与互动音效"
	U.put(box,settings_sfx,40,106,530,46)
	settings_amb=CheckButton.new()
	settings_amb.text="环境底噪（通风 / 走廊回响）"
	U.put(box,settings_amb,40,157,530,46)
	quality=OptionButton.new()
	quality.add_item("画质    /    流畅  ·  关闭抗锯齿")
	quality.add_item("画质    /    平滑  ·  FXAA")
	quality.add_item("画质    /    均衡  ·  2× 抗锯齿")
	quality.add_item("画质    /    精细  ·  4× 抗锯齿")
	quality.add_item("画质    /    高清  ·  8× 抗锯齿")
	U.put(box,quality,40,210,530,40)
	vs_fps=OptionButton.new()
	vs_fps.add_item("帧率    /    30 fps  ·  省电")
	vs_fps.add_item("帧率    /    45 fps")
	vs_fps.add_item("帧率    /    60 fps")
	vs_fps.add_item("帧率    /    不限制  ·  与电脑端一致")
	U.put(box,vs_fps,40,378,530,40)
	vs_shadow=OptionButton.new()
	vs_shadow.add_item("阴影    /    关闭")
	vs_shadow.add_item("阴影    /    低  ·  1024 硬阴影")
	vs_shadow.add_item("阴影    /    高  ·  2048 柔化  ·  与电脑端一致")
	U.put(box,vs_shadow,40,422,530,40)
	vs_fx=OptionButton.new()
	vs_fx.add_item("环境光效    /    省电")
	vs_fx.add_item("环境光效    /    均衡  ·  SSAO")
	vs_fx.add_item("环境光效    /    全开  ·  SSAO / SSR / 体积雾")
	U.put(box,vs_fx,40,466,530,40)
	vs_speed=OptionButton.new()
	vs_speed.add_item("移动速度  /  慢  ·  适配触屏")
	vs_speed.add_item("移动速度  /  标准")
	vs_speed.add_item("移动速度  /  快  ·  与电脑端一致")
	U.put(box,vs_speed,40,510,530,40)
	menu_static_check=CheckButton.new()
	menu_static_check.text="静态主菜单背景（关闭浮尘 / 人影 / 隐藏事件）"
	U.put(box,menu_static_check,40,552,530,32)
	U.label(box,"设置即时生效并自动保存；高画质会增加发热与耗电。",42,588,538,20,13,U.MUTED)
	sound_slider=HSlider.new()
	sound_slider.max_value=100
	sound_slider.step=1
	var level:=U.label(box,"整体音量",43,257,148,35,17)
	U.put(box,sound_slider,192,259,376,32)
	sound_slider.value_changed.connect(func(v):level.text="整体音量  %d%%"%int(v))
	U.label(box,"左手移动，向外推奔跑；右手滑动转动视角。\n轻触右侧按钮调查、跳跃、下蹲和开关手电。" if phone else "WASD 移动   Shift 奔跑   空格 跳跃   C 下蹲   E / 左键 互动\nF  手电    J  线索板    按住 Tab 使用鼠标    Esc  暂停",42,300,538,70,17,U.MUTED)
	U.button(box,"取消",40,610,250,51).pressed.connect(settings_panel.hide)
	U.button(box,"保存设置",308,610,262,51,true).pressed.connect(func():
		audio.set_gain(sound_slider.value/100.0)
		audio.set_enabled(settings_sfx.button_pressed)
		ambient_choice=settings_amb.button_pressed
		VS.save_cfg(VS.FPS_VALUES[vs_fps.selected],quality.selected,vs_shadow.selected,vs_fx.selected,vs_speed.selected)
		_apply_menu_static(menu_static_check.button_pressed)
		VS.apply(self)
		settings_panel.hide()
	)

## 静态背景选项：写配置并即时切换氛围层。
func _apply_menu_static(on: bool) -> void:
	VS.save_menu(on)
	if menu_ambience != null: menu_ambience.set_static_background(on)

func _phone_row(parent:VBoxContainer, caption:String, ctrl:Control, px:int = 21) -> Label:
	var row:=HBoxContainer.new()
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.custom_minimum_size.y=56
	row.add_theme_constant_override("separation",12)
	var lab:=Label.new()
	lab.text=caption
	lab.custom_minimum_size.x=212
	lab.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	lab.add_theme_font_size_override("font_size",px)
	lab.add_theme_color_override("font_color",U.PAPER)
	row.add_child(lab)
	ctrl.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ctrl.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	ctrl.custom_minimum_size.y=48
	row.add_child(ctrl)
	var val:=Label.new()
	val.custom_minimum_size.x=104
	val.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	val.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	val.add_theme_font_size_override("font_size",px-2)
	val.add_theme_color_override("font_color",U.TEAL)
	row.add_child(val)
	parent.add_child(row)
	return val

func _phone_check(parent:VBoxContainer, caption:String) -> Button:
	# 手机端用整行开关按钮代替系统小图标 CheckButton，命中区 56 逻辑像素且状态一眼可辨。
	var cb:=U.button(parent,caption+"      关",0,0,500,56,false,21)
	cb.toggle_mode=true
	cb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cb.add_theme_stylebox_override("pressed",U.style(Color("143b37"),Color("88c9bdcc")))
	cb.add_theme_stylebox_override("hover_pressed",U.style(Color("194843"),Color("a8d9cd")))
	cb.add_theme_color_override("font_pressed_color",U.TEAL)
	cb.toggled.connect(func(on:bool):
		cb.text=caption+("      ✓ 开" if on else "      关")
	)
	return cb

func _phone_option(parent:VBoxContainer, items:Array) -> OptionButton:
	var ob:=OptionButton.new()
	for s in items:
		ob.add_item(str(s))
	ob.custom_minimum_size.y=58
	ob.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ob.add_theme_font_size_override("font_size",19)
	parent.add_child(ob)
	return ob

func _build_phone_settings() -> void:
	# 手机设置页：可滚动 + 大字号/大行高，追加灵敏度、FOV、反转Y、左手模式、震动。
	var box:=_dialog(settings_panel,"游戏设置","夜班配置",620,690)
	phone_scroll=ScrollContainer.new()
	phone_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	U.put(box,phone_scroll,34,102,552,486)
	var vb:=VBoxContainer.new()
	vb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation",12)
	phone_scroll.add_child(vb)
	settings_sfx=_phone_check(vb,"脚步与互动音效")
	settings_amb=_phone_check(vb,"环境底噪（通风 / 病房嗡鸣）")
	sound_slider=HSlider.new()
	sound_slider.max_value=100
	sound_slider.step=1
	var vol_val:=_phone_row(vb,"整体音量",sound_slider)
	sound_slider.value_changed.connect(func(v):
		if vol_val!=null:vol_val.text="%d%%"%int(v)
	)
	quality=OptionButton.new()
	for s in ["画质 / 流畅 · 0.72× 渲染","画质 / 清晰 · 0.82× 渲染","画质 / 均衡 · 0.90× 渲染","画质 / 精细 · 原生渲染","画质 / 高清 · 原生渲染"]:
		quality.add_item(s)
	quality.custom_minimum_size.y=58
	quality.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	quality.add_theme_font_size_override("font_size",19)
	vb.add_child(quality)
	vs_fps=_phone_option(vb,["帧率 / 30 fps · 省电","帧率 / 45 fps","帧率 / 60 fps","帧率 / 不限制"])
	vs_shadow=_phone_option(vb,["阴影 / 关闭","阴影 / 低 · 1024 硬阴影","阴影 / 高 · 2048 柔化"])
	vs_fx=_phone_option(vb,["雾效 / 清淡 · 省电","雾效 / 均衡","雾效 / 浓郁"])
	vs_speed=_phone_option(vb,["移动速度 / 慢 · 适配触屏","移动速度 / 标准","移动速度 / 快"])
	phone_sens=HSlider.new()
	phone_sens.min_value=0.5
	phone_sens.max_value=2.0
	phone_sens.step=0.05
	phone_sens.value=1.0
	phone_sens_val=_phone_row(vb,"视角灵敏度",phone_sens)
	phone_sens.value_changed.connect(func(v):
		if phone_sens_val!=null:phone_sens_val.text="%.2f×"%v
	)
	phone_fov=HSlider.new()
	phone_fov.min_value=VS.FOV_MIN
	phone_fov.max_value=VS.FOV_MAX
	phone_fov.step=1
	phone_fov.value=74.0
	phone_fov_val=_phone_row(vb,"视野 FOV",phone_fov)
	phone_fov.value_changed.connect(func(v):
		if phone_fov_val!=null:phone_fov_val.text="%d°"%int(v)
	)
	phone_invert=_phone_check(vb,"反转 Y 轴")
	phone_left=_phone_check(vb,"左手模式（镜像摇杆与按钮）")
	phone_vibe=_phone_check(vb,"震动反馈（惊吓 / 交互 / 按钮）")
	phone_static_check=_phone_check(vb,"静态主菜单背景（低性能手机）")
	var tip:=Label.new()
	tip.text="设置自动保存，即时生效。手机画质档位决定 3D 渲染分辨率：越低越省电、越不烫。"
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size=Vector2(500,56)
	tip.add_theme_font_size_override("font_size",17)
	tip.add_theme_color_override("font_color",U.MUTED)
	vb.add_child(tip)
	U.button(box,"取消",40,612,250,56,false,21).pressed.connect(settings_panel.hide)
	U.button(box,"保存设置",312,612,262,56,true,21).pressed.connect(func():
		audio.set_gain(sound_slider.value/100.0)
		audio.set_enabled(settings_sfx.button_pressed)
		ambient_choice=settings_amb.button_pressed
		VS.save_cfg(VS.FPS_VALUES[vs_fps.selected],quality.selected,vs_shadow.selected,vs_fx.selected,vs_speed.selected)
		VS.save_touch(phone_sens.value,phone_fov.value,phone_invert.button_pressed,phone_left.button_pressed,phone_vibe.button_pressed)
		_apply_menu_static(phone_static_check.button_pressed)
		VS.apply(self)
		settings_panel.hide()
	)

func _multiplayer_ui() -> void:
	var mb:=_dialog(multiplayer_panel,"多人联机","异地房间号 / 同 WiFi 直连",560,620)
	room_label=U.label(mb,"未加入房间",40,104,480,40,27,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	room_status=U.label(mb,"跨网络联机：房主点「创建异地房间」，朋友输入 6 位房间号加入",40,146,480,42,14,U.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	room_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	U.label(mb,"① 异地联机 · 跨网络，把 6 位房间号发给朋友",40,192,480,24,15,U.TEAL)
	room_input=LineEdit.new()
	room_input.placeholder_text="输入 6 位房间号"
	room_input.max_length=6
	room_input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
	U.put(mb,room_input,40,218,270,48)
	U.button(mb,"加入房间",324,218,196,48,true).pressed.connect(func():net.call("join_relay",room_input.text))
	U.button(mb,"创建异地房间",40,274,480,50,true).pressed.connect(func():net.call("host_relay"))
	direct_hint=U.label(mb,"② 同一 WiFi / 热点 · 直连（不经过互联网）",40,334,480,24,15,U.TEAL)
	U.button(mb,"创建直连房间",40,360,230,44).pressed.connect(func():net.call("host_direct"))
	U.button(mb,"刷新附近房间",290,360,230,44).pressed.connect(func():
		_net_rooms.clear()
		for sb in _scan_btns:sb.visible=false
		room_status.text="正在搜索同一 WiFi 下的房间…"
		net.call("scan_lan",2.4)
	)
	_scan_btns.clear()
	for i in 2:
		var sb:=U.button(mb,"",40,410+i*42,480,38,false,15)
		sb.visible=false
		sb.pressed.connect(_join_scanned.bind(i))
		_scan_btns.append(sb)
	direct_input=LineEdit.new()
	direct_input.placeholder_text="房主 IP 或 IP:端口"
	U.put(mb,direct_input,40,500,330,44)
	U.button(mb,"直连加入",380,500,140,44).pressed.connect(func():net.call("join_direct",direct_input.text))
	room_start=U.button(mb,"重新加入上局",40,552,230,44,false,19 if phone else 16)
	room_start.disabled=true
	room_start.pressed.connect(func():
		if previous_mode == "relay": net.join_relay(previous_room)
		elif previous_mode == "direct": net.join_direct(previous_room)
	)
	U.button(mb,"返回主菜单",290,552,230,44).pressed.connect(func():
		net.call("close")
		_net_members("",[],false)
		multiplayer_panel.hide()
	)

func _join_scanned(idx: int) -> void:
	if idx < 0 or idx >= _net_rooms.size():return
	var r: Dictionary = _net_rooms[idx]
	net.call("join_direct",str(r.get("addr","")))

func _net_scan(rooms: Array) -> void:
	_net_rooms=rooms
	for i in _scan_btns.size():
		var sb: Button = _scan_btns[i]
		if i < rooms.size():
			var r: Dictionary = rooms[i]
			sb.text="加入  %s   ·   %d 人   ·   %s" % [str(r.get("addr","")),int(r.get("n",1)),("第一章 · 住院楼" if int(r.get("ch",0))==1 else "序章 · 门诊楼")]
			sb.visible=true
		else:
			sb.visible=false
	room_status.text=("找到 %d 个附近房间，点下面的按钮直接加入" % rooms.size()) if rooms.size()>0 else "没搜到附近房间：同一 WiFi 请房主点「创建直连房间」；异地请用上面的 6 位房间号"

const DutyStage = preload("res://scripts/duty_stage.gd")
var solo_stage := DutyStage.new()
var team_stage := DutyStage.new()
var member_ids := []
# 1.29 P0-02：稳定席位与 30 秒重连保留（房主权威）。连接 id 会变，席位与夜班状态不变。
const SEAT_KEEP_MS := 30000
var seat_by_conn: Dictionary = {}    # 房主：连接 id -> 席位(1..4)
var conn_by_seat: Dictionary = {}    # 房主权威 / 客端同步：席位 -> 连接 id
var seat_tokens: Dictionary = {}     # 房主：席位 -> 短期重连凭据
var seat_reserved: Dictionary = {}   # 房主：席位 -> 保留到期 ms
var seat_departed: Dictionary = {}   # 房主：席位 -> 已执行过离席转交（防重复）
var my_seat := 1
var my_token := ""
var state_seq := 0
var last_state_seq := -1
var _rejoin_sent := false
var profiles := {}
var ready_for_shift := false
var nickname := LineEdit.new()
var kick_buttons: Array[Button] = []
var ping_delay := 0.0
var ping_stamp := 0
var ping_ms := -1
var changing_in_room := false
# 1.30 P1-3：房间配置版本。章节或异象频率变化时自增，旧准备一律作废。
var room_cfg_ver := 0
var lobby_pace := 1
var lobby_cfg_hint := ""
var lobby_pace_btn: Button
# 1.34 大厅：房间号复制与中转重连状态提示。
var lobby_copy: Button
var lobby_net_state: Label
var _reconnect_notice := false

func _build_lobby() -> void:
	lobby_panel = _overlay(menu, "Lobby")
	lobby_panel.visibility_changed.connect(_menu_focus)
	var b := _dialog(lobby_panel, "夜班值班室", "人员交接", 1040, 650)
	lobby_code = U.label(b,"",330,26,470,50,23,U.TEAL,HORIZONTAL_ALIGNMENT_CENTER)
	lobby_copy = U.button(b,"复制",810,32,96,38,false,16)
	lobby_copy.pressed.connect(_copy_room_code)
	lobby_net_state = U.label(b,"",40,70,960,26,15,U.TEAL,HORIZONTAL_ALIGNMENT_CENTER)
	lobby_hint = U.label(b,"",40,98,960,31,16,U.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 4:
		var x := 40 + i * 240
		var row := U.panel(b,x+3,139,234,316,Color("0c181abc"))
		U.rect(row,0,0,234,3,U.RED if i==0 else U.TEAL)
		var slot := U.label(row,"",4,243,226,68,17,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
		lobby_slots.append(slot)
		var kick := U.button(row,"移出",158,8,68,36,false,15)
		kick.pressed.connect(_kick_member.bind(i))
		kick_buttons.append(kick)
	U.put(b,team_stage,40,187,960,198)
	team_stage.setup(4)
	nickname.placeholder_text = "输入昵称"
	nickname.max_length = 10
	U.put(b,nickname,40,470,222,51)
	nickname.text_changed.connect(func(_value): ready_for_shift = false; _send_profile())
	U.button(b,"更换人物",274,470,195,51).pressed.connect(func():
		changing_in_room = true
		character_page.open(CharacterRoster.current_id())
		menu.move_child(character_panel,-1)
		character_panel.show()
	)
	lobby_ch_btn = U.button(b,"",481,470,339,51)
	lobby_ch_btn.pressed.connect(_lobby_toggle_ch)
	lobby_pace_btn = U.button(b,"",826,470,174,51,false,16)
	lobby_pace_btn.pressed.connect(_lobby_toggle_pace)
	lobby_status = U.label(b,"",40,542,415,60,16,U.MUTED)
	lobby_start = U.button(b,"开始夜班",481,542,304,60,true)
	lobby_start.pressed.connect(func():
		if net.is_host:
			if lobby_start.disabled: return
			# 开局前逐人核对确认过的配置版本，旧准备不能直接开局。
			if not _cfg_all_acked():
				lobby_status.text = "仍有队友未确认新配置，无法开局"
				return
			net.start_game()
		else:
			ready_for_shift = not ready_for_shift
			_send_profile()
	)
	U.button(b,"离开房间",800,542,200,60).pressed.connect(_leave_room)
	_set_lobby_ch(0)
	_update_lobby_pace()

## 1.34：把 6 位房间号放进剪贴板，异地邀请不再需要手抄。
func _copy_room_code() -> void:
	if lobby_net_state == null: return
	var code: String = "" if net == null else str(net.get("room_code"))
	if code == "":
		lobby_net_state.text = "直连房间请把上面的地址发给队友"
		return
	DisplayServer.clipboard_set(code)
	lobby_net_state.text = "房间号 " + code + " 已复制"

## 1.34：中转闪断时大厅显示自动重连进度与恢复结果。
func _tick_lobby_net_state() -> void:
	if lobby_net_state == null or lobby_panel == null or not lobby_panel.visible: return
	var left: float = 0.0 if net == null else float(net.get("_reconnect_left"))
	if left > 0.0:
		lobby_net_state.text = "连接中断，正在自动重连…（%d 秒）" % int(ceil(left))
		_reconnect_notice = true
	elif _reconnect_notice:
		_reconnect_notice = false
		var active: bool = net != null and bool(net.get("active"))
		lobby_net_state.text = "已重连回房间，席位与准备状态保留" if active else "重连超时，请返回房间列表重新加入"

func _update_lobby_pace() -> void:
	if lobby_pace_btn == null: return
	var host: bool = net!=null and bool(net.get("active")) and bool(net.get("is_host"))
	lobby_pace_btn.text = "异象频率 · " + ["仅剧情","标准","密集"][lobby_pace] + ("（点击切换）" if host else "")
	lobby_pace_btn.disabled = not host

func _kick_member(index: int) -> void:
	if net.is_host and index > 0 and index < member_ids.size():
		net.send_event("dismiss",str(member_ids[index]))

func _leave_room() -> void:
	net.close()
	ready_for_shift = false
	lobby_cfg_hint = ""
	profiles.clear()
	lobby_panel.hide()
	multiplayer_panel.show()

func _send_profile() -> void:
	if net == null or not net.active or in_game or loading_busy: return
	if not net.is_host and not member_ids.has(1): return
	var data := [nickname.text.strip_edges(), CharacterRoster.current_id(), ready_for_shift, ping_ms, room_cfg_ver]
	profiles[net.my_id] = data
	net.send_event("profile", JSON.stringify(data))
	_draw_team()

func _draw_team() -> void:
	if member_ids.is_empty(): return
	var waiting := 0
	var stale := 0
	for i in 4:
		var slot: Label = lobby_slots[i]
		kick_buttons[i].visible = net.is_host and i > 0 and i < member_ids.size()
		if i >= member_ids.size():
			slot.text = "空位 · 等待加入"
			team_stage.dress(i,"")
			continue
		var id: int = member_ids[i]
		var data: Array = profiles.get(id, ["","default",false,-1,0])
		while data.size() < 5: data.append(0)
		# 1.30 P1-3：只有确认当前配置版本的准备才算数。
		var ack: bool = int(data[4]) == room_cfg_ver
		var prepared: bool = bool(data[2]) and ack
		var nick: String = data[0] if data[0] != "" else "值班员 %02d" % (i+1)
		var state := "房主" if id == 1 else ("已准备" if prepared else ("待重新准备" if not ack else "未准备"))
		if id != 1 and not prepared: waiting += 1
		if id != 1 and not ack: stale += 1
		var latency := "  %d ms" % int(data[3]) if data[3] >= 0 and id != 1 else ""
		slot.text = nick + (" · 你" if id == net.my_id else "") + "\n" + state + latency
		slot.add_theme_color_override("font_color",U.TEAL if id == 1 or prepared else U.PAPER)
		team_stage.dress(i,data[1])
	if stale == 0: lobby_cfg_hint = ""
	lobby_status.text = "%d / 4 人    %s" % [member_ids.size(), "等待 %d 人准备" % waiting if waiting else "人员就绪"]
	if lobby_cfg_hint != "": lobby_status.text += "\n" + lobby_cfg_hint
	lobby_start.disabled = net.is_host and (waiting > 0 or stale > 0)
	lobby_start.text = "开始夜班" if net.is_host else ("取消准备" if ready_for_shift else "准备")

func _room_event(sender: int, kind: String, text: String) -> void:
	if not net.active or in_game or loading_busy or text.length() > 256: return
	if kind == "dismiss" and sender == 1 and text == str(net.my_id):
		previous_room = ""
		_leave_room()
		room_status.text = "房主已将你移出房间"
	elif kind == "profile":
		var data = JSON.parse_string(text)
		if not data is Array or data.size() < 4 or data.size() > 6: return
		if not data[0] is String or not data[1] is String or not data[2] is bool or not data[3] is float: return
		if CharacterRoster.find(data[1]).is_empty(): return
		data[0] = data[0].strip_escapes().left(10)
		while data.size() < 5: data.append(0)
		# 房主只认与当前配置版本一致的准备，防止旧准备跨配置生效。
		if int(data[4]) != room_cfg_ver: data[2] = false
		profiles[sender] = data
		_draw_team()
	elif kind == "ping" and net.is_host and text.is_valid_int():
		net.send_event("pong",str(sender) + "/" + text)
	elif kind == "pong" and sender == 1 and text == str(net.my_id) + "/" + str(ping_stamp):
		ping_ms = Time.get_ticks_msec() - ping_stamp
		_send_profile()


func _lobby_toggle_ch() -> void:
	if not (net!=null and bool(net.get("active")) and bool(net.get("is_host"))):return
	_set_lobby_ch(1 - lobby_ch)
	net.set("selected_chapter",lobby_ch)
	_bump_room_cfg("开始章节改为" + ("住院楼" if lobby_ch == 1 else "门诊楼"))
	net.call("send_cmd","lobby_ch",str(lobby_ch))

func _lobby_toggle_pace() -> void:
	if not (net!=null and bool(net.get("active")) and bool(net.get("is_host"))):return
	lobby_pace = (lobby_pace + 1) % 3
	_bump_room_cfg("异象频率改为" + ["仅剧情","标准","密集"][lobby_pace])

## 房间配置变化：版本自增、清空所有准备、突出变化并广播给全体。
func _bump_room_cfg(reason: String) -> void:
	room_cfg_ver += 1
	ready_for_shift = false
	lobby_cfg_hint = "配置已更新（" + reason + "）：请重新准备"
	for id in profiles.keys():
		var d: Array = profiles[id]
		while d.size() < 5: d.append(0)
		d[2] = false
		d[4] = room_cfg_ver if id == net.my_id else 0
		profiles[id] = d
	shift.intensity = lobby_pace
	_update_lobby_pace()
	_send_profile()
	_draw_team()
	net.call("send_cmd","lobby_cfg","%d/%d/%d/%s" % [room_cfg_ver,lobby_ch,lobby_pace,reason])

## 开局前逐人核对确认过的配置版本。
func _cfg_all_acked() -> bool:
	for id in member_ids:
		if id == 1: continue
		var d: Array = profiles.get(id, [])
		if d.size() < 5 or int(d[4]) != room_cfg_ver: return false
	return true

func _set_lobby_ch(ch: int) -> void:
	lobby_ch=clampi(ch,0,1)
	if lobby_ch_btn==null:return
	var host: bool = net!=null and bool(net.get("active")) and bool(net.get("is_host"))
	lobby_ch_btn.text="开始章节：%s%s" % [("第一章 · 住院楼" if lobby_ch==1 else "序章 · 门诊楼"),("（点击切换）" if host else "")]
	lobby_ch_btn.disabled=not host

func _refresh_lobby(code:String,ids:Array,host:bool)->void:
	if lobby_panel==null:return
	var relay:bool=str(net.get("mode"))=="relay" and bool(net.get("active"))
	var addr:String=str(net.get("direct_addr"))
	lobby_code.text=("房间号   "+code) if code!="" else ("直连地址   "+addr)
	if lobby_net_state != null and lobby_net_state.text.begins_with("房间号 "): lobby_net_state.text=""
	if relay:
		lobby_hint.text="把 6 位房间号发给朋友，异地也能加入（无需同一 WiFi）"
	elif code!="":
		lobby_hint.text="把房间号给队友，输入即可加入"
	else:
		lobby_hint.text="把上面的 IP 给队友，在「直连加入」里输入即可加入（同一 WiFi / 热点）"
	member_ids = ids.duplicate()
	for id in profiles.keys():
		if not ids.has(id): profiles.erase(id)
	if host:
		net.selected_chapter = lobby_ch
		net.send_cmd("lobby_ch",str(lobby_ch))
		# 新成员或成员变化时补齐当前配置版本，保证全场版本号一致。
		net.send_cmd("lobby_cfg","%d/%d/%d/%s" % [room_cfg_ver,lobby_ch,lobby_pace,"房间设置"])
	_draw_team()
	_send_profile()
	_set_lobby_ch(lobby_ch)
	_update_lobby_pace()

func _loading_step(percent:int, text:String)->void:
	if phone:preload("res://scripts/models.gd").pump_mobile()
	loading.stage(float(percent)*0.01, text+"…")
	print("[NightWard] ",Time.get_ticks_msec()," ms | ",percent,"% ",text)
	await get_tree().process_frame

func _enter_with_loading(chapter_index:=0, restore:Dictionary={})->void:
	if loading_busy:return
	loading_busy=true
	if "--no-loading" in OS.get_cmdline_user_args():
		start_game(chapter_index,Callable(),restore)
		loading_busy=false
		_net_after_enter()
		return
	loading.begin()
	loading.set_place("住院楼" if chapter_index == 1 else "门诊楼")
	loading.stage(0.10,"正在核对值班表…")
	if phone and not worlds.has(chapter_index):
		preload("res://scripts/models.gd").prepare_mobile(chapter_index)
	if phone:await get_tree().process_frame
	else:await get_tree().create_timer(0.14).timeout
	# 首次进入时按实际建模步骤让出帧，而不是先等固定时间再阻塞整帧。
	if phone and not worlds.has(chapter_index):
		await start_game(chapter_index,_loading_step,restore)
	else:
		loading.stage(0.68,"登记病历与值班日志…")
		start_game(chapter_index,Callable(),restore)
	await loading.finish()
	loading_busy=false
	print("[NightWard] ",Time.get_ticks_msec()," ms | hospital ready")
	_net_after_enter()

func _start_or_continue() -> void:
	if chapter_panel.visible: return
	if has_save: _continue_saved()
	else: _begin_chapter(0)

func _open_chapters() -> void:
	pending_chapter = -1
	chapter_note.text = "重新开始将覆盖单人存档" if has_save else "选择故事起点"
	chapter_panel.show()

func _select_chapter(idx: int) -> void:
	if has_save and pending_chapter != idx:
		pending_chapter = idx
		chapter_note.text = "再次点击「%s」确认覆盖存档" % ["门诊楼", "住院楼"][idx]
		return
	chapter_panel.hide()
	_begin_chapter(idx)

func _begin_chapter(idx:int)->void:
	# 从主菜单直接进入第一章（住院楼）；与序章共用加载页与世界接口。
	if loading_busy or settings_panel.visible or multiplayer_panel.visible or (character_panel!=null and character_panel.visible) or (lobby_panel!=null and lobby_panel.visible) or start_button.disabled:return
	if is_instance_valid(net) and net.is_inside_tree() and net.get("active"):
		net.call("close")
	_net_clear_remote()
	_clear_save()
	start_button.disabled=true
	await _enter_with_loading(idx)
	start_button.disabled=false

func _continue_saved()->void:
	if loading_busy or settings_panel.visible or multiplayer_panel.visible or (character_panel!=null and character_panel.visible) or (lobby_panel!=null and lobby_panel.visible) or start_button.disabled:return
	var d:=_read_save()
	if d.is_empty():
		_refresh_continue()
		return
	if is_instance_valid(net) and net.is_inside_tree() and net.get("active"):
		net.call("close")
	_net_clear_remote()
	var ch:int=clampi(int(d.get("chapter",0)),0,1)
	start_button.disabled=true
	await _enter_with_loading(ch,d)
	start_button.disabled=false

func _overlay(parent:Control,id:String)->Control:
	var screen:=Control.new()
	screen.name=id
	U.put(parent,screen,0,0,parent.size.x,parent.size.y)
	var veil:=U.rect(screen,0,0,parent.size.x,parent.size.y,Color("02090bd1"))
	veil.mouse_filter=Control.MOUSE_FILTER_STOP
	screen.hide()
	_overlays.append(screen)
	return screen

func _dialog(parent:Control,title:String,tag:String,w:int,h:int)->Panel:
	var p:=U.panel(parent,(parent.size.x-w)*0.5,(parent.size.y-h)*0.5,w,h)
	U.rect(p,0,0,w,4,U.RED)
	U.label(p,title,40,26,w-205,50,30)
	var caption:=U.label(p,tag,w-230,31,190,46,16,U.TEAL,HORIZONTAL_ALIGNMENT_RIGHT)
	caption.name="Caption"
	U.rect(p,40,92,w-80,1,Color("d2e9db38"))
	return p

func _menu_focus()->void:
	# 遮罩下的菜单不接收键盘焦点。
	if not menu.visible or multiplayer_panel==null:return
	var blocked:=chapter_panel.visible or settings_panel.visible or multiplayer_panel.visible or (lobby_panel!=null and lobby_panel.visible) or (character_panel!=null and character_panel.visible) or (update_panel!=null and update_panel.visible)
	solo_stage.visible = not blocked
	for item in [start_button,menu_frame.get_node("Chapters"),menu_frame.get_node("Config"),menu_frame.get_node("Multi"),menu_frame.get_node("Character"),menu_frame.get_node("Intensity")]:
		item.focus_mode=Control.FOCUS_NONE if blocked else Control.FOCUS_ALL

func _open_settings() -> void:
	if multiplayer_panel.visible or (character_panel!=null and character_panel.visible) or (lobby_panel!=null and lobby_panel.visible) or start_button.disabled:return
	sound_slider.value=round(audio.gain*100)
	settings_sfx.button_pressed=audio.is_enabled()
	settings_amb.button_pressed=ambient_choice
	VS.load_cfg()
	quality.selected=VS.aa
	vs_fps.selected=maxi(0,VS.FPS_VALUES.find(VS.fps))
	vs_shadow.selected=VS.shadow
	vs_fx.selected=VS.fx
	vs_speed.selected=VS.speed
	if phone_mobile_controls_ready():
		phone_sens.value=VS.look_sens
		phone_fov.value=VS.fov
		phone_invert.button_pressed=VS.invert_y
		phone_left.button_pressed=VS.left_handed
		phone_vibe.button_pressed=VS.vibration
	if phone_static_check != null: phone_static_check.button_pressed = VS.static_background
	if menu_static_check != null: menu_static_check.button_pressed = VS.static_background
	settings_panel.show()

func phone_mobile_controls_ready()->bool:
	return phone_sens!=null and phone_fov!=null and phone_invert!=null and phone_left!=null and phone_vibe!=null

func _refresh_char_button() -> void:
	if char_button==null:return
	var e:=CharacterRoster.current()
	character_name.text = str(e.name)
	solo_stage.dress(0,e.id)
	var thumb := CharacterRoster.thumb_path(e.id)
	character_thumb.texture = load(thumb) if thumb != "" else null

func _open_characters() -> void:
	if settings_panel.visible or multiplayer_panel.visible or (lobby_panel!=null and lobby_panel.visible) or start_button.disabled:return
	character_page.open(CharacterRoster.current_id())
	character_panel.show()

func _on_character_confirmed(id:String) -> void:
	if CharacterRoster.set_current(id):
		_refresh_char_button()
		if player!=null:player.set_character(id)

func _on_character_closed() -> void:
	if changing_in_room:
		changing_in_room = false
		ready_for_shift = false
		_send_profile()
	_refresh_char_button()
	if character_panel!=null:character_panel.hide()

func _open_multiplayer() -> void:
	if not is_instance_valid(net) or not net.is_node_ready():return
	if not settings_panel.visible and not (character_panel!=null and character_panel.visible) and not (lobby_panel!=null and lobby_panel.visible) and not start_button.disabled:
		multiplayer_panel.show()
		if direct_hint!=null:
			direct_hint.text="② 同 WiFi 直连 · 本机 %s / v%d" % [str(net.call("local_ip")),int(net.call("_local_version"))]
		net.call("_members")

func _build_hud() -> void:
	var vp:=get_viewport_rect().size
	var ui_full:=Control.new()
	ui_full.name="UI"
	ui_full.theme=menu.theme
	ui_full.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(ui_full)
	_full(ui_full)
	# 1.14：紧张值高时四周泛暗红暗角（低理智的视觉反馈）。
	stress_vignette=TextureRect.new()
	stress_vignette.name="StressVignette"
	stress_vignette.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stress_vignette.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stress_vignette.stretch_mode=TextureRect.STRETCH_SCALE
	var sg:=Gradient.new()
	sg.offsets=PackedFloat32Array([0.0,0.44,0.86,1.0])
	sg.colors=PackedColorArray([Color(0.18,0.01,0.01,0.0),Color(0.20,0.01,0.01,0.0),Color(0.24,0.01,0.01,0.55),Color(0.10,0.0,0.0,0.95)])
	var sgt:=GradientTexture2D.new()
	sgt.gradient=sg
	sgt.width=256
	sgt.height=256
	sgt.fill=GradientTexture2D.FILL_RADIAL
	sgt.fill_from=Vector2(0.5,0.5)
	sgt.fill_to=Vector2(1.0,0.5)
	stress_vignette.texture=sgt
	stress_vignette.modulate=Color(1,1,1,0)
	U.put(ui_full,stress_vignette,0,0,vp.x,vp.y)
	var ui:=Control.new()
	ui.name="Frame"
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.put(ui_full,ui,0,0,1280,720)
	ui_frame=ui
	watch.build(ui,self)
	if phone:
		deck=Deck.new()
		deck.mount(ui,self)
	U.icon(ui,"target",628,348)
	focus_ring=Control.new()
	focus_ring.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(focus_ring)
	focus_ring.draw.connect(func():
		for i in 4:
			var angle:=i*PI*0.5
			focus_ring.draw_arc(Vector2.ZERO,10.0,angle+0.27,angle+1.31,12,Color("ffc973"),1.7,true)
	)
	focus_ring.hide()
	subtitle_bg=U.panel(ui,0,0,30,52 if phone else 44,Color("091416db"))
	subtitle_bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	subtitle=U.label(subtitle_bg,"",0,0,30,52 if phone else 44,22 if phone else 18,U.PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	subtitle_bg.hide()
	var prompt_h:=54 if phone else 44
	prompt_bg=U.panel(ui,0,0,30,prompt_h,Color("071216e6"))
	prompt_bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if phone:U.icon(prompt_bg,"arrow",14,15,U.TEAL)
	else:U.keycap(prompt_bg,"E",12,10)
	prompt_label=U.label(prompt_bg,"",56 if phone else 51,0,30,prompt_h,22 if phone else 17)
	prompt_bg.hide();focus_ring.hide()
	flash_rect=U.rect(ui_full,0,0,vp.x,vp.y,Color(0.75,0.04,0.03,0))
	flash_rect.name="Flash"
	doc_panel=_overlay(ui_full,"DocPanel")
	var dp:=_paper(doc_panel,"门诊档案    /    阅读记录",790,534)
	doc_title=U.label(dp,"",48,82 if phone else 88,696,66 if phone else 62,38 if phone else 32,Color("812d23"))
	doc_title.add_theme_font_override("font",title_font)
	doc_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	doc_body=RichTextLabel.new()
	U.put(dp,doc_body,48,166 if phone else 171,694,262 if phone else 246)
	doc_body.add_theme_font_size_override("normal_font_size",26 if phone else 21)
	doc_body.add_theme_constant_override("line_separation",11 if phone else 9)
	doc_body.add_theme_color_override("default_color",U.INK)
	U.button(dp,"收起" if phone else "收起    E / Esc",510,444 if phone else 448,230,62 if phone else 50,true,23 if phone else 19).pressed.connect(_close_doc)
	journal_panel=_overlay(ui_full,"Journal")
	var jp:=_paper(journal_panel,"线索板    /    夜班记录",882,596)
	var scroll:=ScrollContainer.new()
	scroll.name="Scroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	U.put(jp,scroll,46,105,790,375)
	var list:=VBoxContainer.new()
	list.name="List"
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",16)
	scroll.add_child(list)
	U.label(jp,"按收集时间倒序排列",48,508,420,50,20 if phone else 16,Color("695f4e"))
	U.button(jp,"返回医院" if phone else "返回医院    J / Esc",585,506,248,60 if phone else 50,true,23 if phone else 19).pressed.connect(_close_journal)
	pause_panel=_overlay(ui_full,"Pause")
	var pb:=_dialog(pause_panel,"夜班暂停","",478,390 if phone else 354)
	watch.paused_clock=pb.get_node("Caption")
	if phone:
		U.button(pb,"继续游戏",40,110,398,64,true,25).pressed.connect(_resume)
		U.button(pb,"返回主菜单",40,190,398,60,false,23).pressed.connect(back_to_menu)
		pause_help=U.button(pb,"操作说明",40,258,398,54,false,22)
		pause_help.pressed.connect(func():
			pause_panel.hide()
			_resume()
			if deck!=null and deck.has_method("show_onboarding"):deck.show_onboarding()
		)
		U.label(pb,"进度已自动保存，可随时回主菜单继续夜班。",40,318,398,44,18,U.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		U.button(pb,"继续游戏    Esc",40,121,398,54,true,19).pressed.connect(_resume)
		U.button(pb,"返回主菜单",40,191,398,51).pressed.connect(back_to_menu)
		U.label(pb,"进度已自动保存，可随时回主菜单继续夜班。",40,261,398,45,16,U.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	# 贴脸突脸层：盖在所有 HUD 与档案面板之上，平时完全不绘制。
	scare_shade=U.rect(ui_full,0,0,vp.x,vp.y,Color(0,0,0,0))
	scare_shade.name="ScareShade"
	scare_shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	scare_face=TextureRect.new()
	scare_face.name="ScareFace"
	U.put(ui_full,scare_face,0,0,vp.x,vp.y)
	face_textures=[load("res://assets/scare/face_ghost.jpg"),load("res://assets/scare/face_ward.jpg"),load("res://assets/scare/face_vhs.jpg")]
	scare_face.texture=face_textures[0]
	scare_face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	scare_face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scare_face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	scare_face.pivot_offset=vp*0.5
	scare_face.modulate=Color(1,1,1,1)
	scare_face.hide()

func _paper(parent:Control,heading:String,w:int,h:int)->Panel:
	var p:=U.panel(parent,(parent.size.x-w)*0.5,(parent.size.y-h)*0.5,w,h,Color("e6ddc5"))
	p.name="Panel"
	U.rect(p,0,0,8,h,Color("8e3027"))
	U.icon(p,"cross",48,36,U.RED)
	U.label(p,heading,87,23,480,48,25 if phone else 21,U.INK)
	U.label(p,"市立第二医院    ·    1993",w-322,23,273,48,19 if phone else 16,Color("706350"),HORIZONTAL_ALIGNMENT_RIGHT)
	U.rect(p,48,81,w-96,2,Color("8e3027"))
	U.rect(p,48,h-106,w-96,1,Color("89795e80"))
	return p

func _pause()->void:
	if shift.console.visible:
		shift.console.close()
		return
	if shift.blocked():return
	if not in_game or doc_panel.visible or journal_panel.visible or _transitioning:return
	_save_now()
	audio.set_ambient(false)
	audio.stop_voice()
	audio.set_heartbeat(0.0)
	pause_panel.show()
	prompt_bg.hide();focus_ring.hide()
	if phone:deck.release_all()
	player.input_enabled=false
	player.release_mouse()
	# 1.15：联机中暂停不冻结世界（队友还在走），只收起自己的输入。
	if net!=null and bool(net.get("active")):
		world.process_mode=Node.PROCESS_MODE_INHERIT
	else:
		world.process_mode=Node.PROCESS_MODE_DISABLED

func _resume()->void:
	audio.set_ambient(ambient_choice)
	pause_panel.hide()
	world.process_mode=Node.PROCESS_MODE_INHERIT
	player.input_enabled=true
	player.mouse_capture()

func _flash_state(on:bool)->void:
	watch.flash(on,flash_icon)

func _process(delta:float)->void:
	_tick_lobby_net_state()
	if lobby_panel.visible and net != null and net.active and not net.is_host and member_ids.has(1):
		ping_delay -= delta
		if ping_delay <= 0:
			ping_delay = 3.0
			ping_stamp = Time.get_ticks_msec()
			net.send_event("ping",str(ping_stamp))
	# 时间仅由游玩时间推进，暂停、阅读和线索板不会消耗夜班时间。
	if in_game:
		shift.tick(delta)
		if not loading_busy and not _net_pending_join.is_empty() and world.staged.is_empty(): _net_after_enter()
	_tick_seats()
	if in_game and player!=null and player.input_enabled:
		watch.tick(delta,world)
	# 1.29 P0-03：合闸倒计时持续显示在所有手机的任务栏（watch.tick 每 0.2s 刷新，此处追加不累积）。
	if shift.remaining > 0 and watch.objective != null and player != null and player.input_enabled:
		watch.objective.text += "  ·  合闸倒计时 %ds" % int(ceil(shift.remaining))
	_tick_state_fx(delta)
	# 自动保存：游玩中每 2.5s 一次（拿取/阅读时也会立刻存），切后台/暂停时再存一次。
	if in_game and not loading_busy and player!=null and world!=null and world.staged.is_empty() and not pause_panel.visible:
		_save_accum+=delta
		if _save_accum>=2.5:
			_save_accum=0.0
			_save_now()
	# 手机端每 5 秒向 logcat 输出帧时间分位数 + draw call（--benchmark 时解除 30fps 上限）。
	if phone and in_game:
		perf_t += delta
		perf_frames.append(delta*1000.0)
		if perf_t >= 5.0:
			perf_t = 0.0
			_log_perf()
	if net!=null and bool(net.get("active")) and in_game and player!=null:
		pose_timer-=delta
		if pose_timer<=0.0:
			pose_timer=0.1
			net.call("send_pose",player.global_position,player.yaw,player.pitch,player.flash_on,player.crouching,player.char_id,player.airborne)
	_tick_remote(delta)
	if in_game and deferred_face != "" and not (doc_panel.visible or journal_panel.visible or pause_panel.visible or loading_busy):
		var message := deferred_face
		deferred_face = ""
		_play_face(message)

# 1.14：把玩家的手电电量/体力/紧张值同步到 HUD、屏幕暗角与心跳。
func _tick_state_fx(_delta: float) -> void:
	if stress_vignette != null:
		if not in_game or player == null or pause_panel.visible or doc_panel.visible:
			stress_vignette.modulate.a = 0.0
		else:
			var tn: float = player.tension
			stress_vignette.modulate.a = clampf((tn - 0.22) / 0.78, 0.0, 1.0) * 0.6
	if in_game and player != null and watch != null and watch.has_method("set_vitals"):
		watch.set_vitals(player.battery, player.flash_on, player.battery <= 0.25, player.stamina, player.exhausted)

func _log_perf()->void:
	var n:=perf_frames.size()
	if n<=0:return
	var arr:Array=perf_frames.duplicate()
	arr.sort()
	var total:=0.0
	for v in arr:total+=float(v)
	var avg:=total/float(n)
	var p50:=float(arr[clampi(int(n*0.50),0,n-1)])
	var p95:=float(arr[clampi(int(n*0.95),0,n-1)])
	var p99:=float(arr[clampi(int(n*0.99),0,n-1)])
	var worst:=float(arr[n-1])
	var draws:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims:=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("[PERF] fps=%.1f avg_ms=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.1f draw_calls=%d primitives=%d frames=%d chapter=%d" % [
		1000.0/maxf(avg,0.001),avg,p50,p95,p99,worst,draws,prims,n,chapter])
	perf_frames.clear()

# ========================= 房间号联机（2-4 人合作） =========================
const NetScript=preload("res://scripts/net_session.gd")
const BNet=preload("res://scripts/builder.gd")

func _init_net()->void:
	if not is_inside_tree():return
	net=NetScript.get_session(get_tree())
	if not is_instance_valid(net) or not net.is_inside_tree():
		net=null
		return
	net.set("on_interact",Callable(self,"_net_interact"))
	net.set("on_pose",Callable(self,"_net_pose"))
	net.set("on_event",Callable(self,"_net_event"))
	net.set("on_members",Callable(self,"_net_members"))
	net.set("on_room",Callable(self,"_net_room"))
	# 1.15 联机：附近房间 / 中途加入 / 状态对齐 / 房主指令 / 房主离开。
	net.set("on_scan",Callable(self,"_net_scan"))
	net.set("on_peer_join",Callable(self,"_net_peer_join"))
	net.set("on_state",Callable(self,"_net_state"))
	net.set("on_cmd",Callable(self,"_net_cmd"))
	net.set("on_host_left",Callable(self,"_net_host_left"))
	# 1.29.2：中转闪断自动重连成功后立刻重发席位凭据。
	net.set("on_relay_rejoined",Callable(self,"_net_relay_rejoined"))
	var ua:=OS.get_cmdline_user_args()
	if "--net-host" in ua:
		net.call("host_room")
	elif "--net-join" in ua:
		var i:=ua.find("--net-join")
		if i+1<ua.size():net.call("join_room",ua[i+1])
	elif "--net-direct-host" in ua:
		net.call("host_direct")
	elif "--net-relay-host" in ua:
		net.call("host_relay")
	elif "--net-relay-join" in ua:
		var k:=ua.find("--net-relay-join")
		if k+1<ua.size():net.call("join_relay",ua[k+1])
	elif "--net-direct-join" in ua:
		var j:=ua.find("--net-direct-join")
		if j+1<ua.size():net.call("join_direct",ua[j+1])

func _remote_avatar(id: int, skin: String) -> Node3D:
	if CharacterRoster.find(skin).is_empty(): skin = CharacterRoster.DEFAULT_ID
	if remote_players.has(id):
		var existing: Node3D = remote_players[id]
		if existing.get_meta("skin") == skin: return existing
		_remove_peer(id)
	var n := Node3D.new()
	n.name = "Peer%d" % id
	n.set_meta("skin", skin)
	world_root.add_child(n)
	var actor := CharacterActor.new()
	n.add_child(actor)
	if actor.setup(skin):
		remote_actors[id] = actor
	else:
		actor.queue_free()
		var mat := BNet.m("peer", Color("889693"))
		BNet.cyl(n, 0.21, 1.04, Vector3(0, 0.62, 0), mat, 10)
		BNet.sph(n, 0.18, Vector3(0, 1.30, 0), mat)
	var lamp := SpotLight3D.new()
	lamp.name = "Torch"
	lamp.spot_range = 18.0
	lamp.spot_angle = 34.0
	lamp.light_color = Color(1.0, 0.92, 0.78)
	lamp.light_energy = 3.0
	lamp.position = Vector3(0.18, float(CharacterRoster.find(skin).h) * 0.73, -0.30)
	n.add_child(lamp)
	remote_players[id] = n
	return n

func _remove_peer(id: int) -> void:
	_net_pending_join.erase(id)
	if remote_players.has(id): remote_players[id].queue_free()
	remote_players.erase(id)
	remote_targets.erase(id)
	remote_actors.erase(id)

var pending_interactions:Array[Array]=[]
func _net_interact(sender:int,p:Vector3,d:Vector3,e:float)->void:
	var seat := seat_of(sender) if net != null and net.is_host else 1
	if seat == 0 or shift.finished or shift.status.has(str(seat)): return
	if loading_busy and not in_game:
		# 联机时，先加载完的队友可能已经捡取钥匙，待交互表完整后再应用。
		if pending_interactions.size()<128:pending_interactions.append([sender,p,d,e])
		return
	if world==null:return
	net_remote_event=(sender!=int(net.get("my_id")))
	world.interact(p,d,e)
	net_remote_event=false

func _net_pose(sender: int, p: Vector3, yaw: float, pitch: float, flash: bool, crouch: bool, remove: bool, skin := "default", airborne := false) -> void:
	if sender == int(net.get("my_id")): return
	if remove:
		_remove_peer(sender)
		return
	if not in_game or not p.is_finite() or not is_finite(yaw) or not is_finite(pitch): return
	var n := _remote_avatar(sender, skin)
	var now := Time.get_ticks_msec()
	var velocity := Vector3.ZERO
	var last: Dictionary = remote_targets.get(sender, {})
	if last.is_empty() or n.global_position.distance_to(p) > 8.0:
		n.global_position = p
		n.rotation.y = yaw
		n.get_node("Torch").rotation.x = pitch
	else:
		# 用连续的网络采样计算步速，避免插值残差让静止的队友原地踏步。
		var elapsed := clampf((now - int(last.ms)) * 0.001, 0.06, 0.4)
		velocity = (p - last.p) / elapsed
		velocity.y = 0.0
	remote_targets[sender] = {"p":p, "yaw":yaw, "pitch":clampf(pitch, -1.25, 1.25),
		"crouch":crouch, "flash":flash, "airborne":airborne, "velocity":velocity, "ms":now}
	var seat := seat_of(sender) if net != null and net.is_host else 1
	n.get_node("Torch").visible = flash and not (seat != 0 and shift.status.has(str(seat)))
	if last.is_empty() and seat != 0 and shift.status.has(str(seat)): shift.update_cover()

func _tick_remote(delta: float) -> void:
	for id in remote_targets:
		var n: Node3D = remote_players[id]
		var t: Dictionary = remote_targets[id]
		var weight := 1.0 - exp(-15.0 * delta)
		var prev := n.global_position
		n.global_position = n.global_position.lerp(t.p, weight)
		# 角度用最短路径插值，跨 ±180° 不会绕一整圈。
		n.rotation.y = lerp_angle(n.rotation.y, t.yaw, weight)
		var lamp := n.get_node("Torch") as SpotLight3D
		lamp.rotation.x = lerpf(lamp.rotation.x, t.pitch, weight)
		var actor: CharacterActor = remote_actors.get(id)
		if actor == null: continue
		# 1.30 P1-2：以插值后的实际位移驱动步幅，停包或插值残差都不会原地踏步。
		var moved: Vector3 = (n.global_position - prev) / maxf(delta, 0.001)
		moved.y = 0.0
		if moved.length() < 0.08: moved = Vector3.ZERO
		elif moved.length() > PlayerController.SPRINT_SPEED * 1.6:
			moved = moved.normalized() * PlayerController.SPRINT_SPEED * 1.6
		var v: Vector3 = moved.rotated(Vector3.UP, -float(t.yaw))
		actor.set_flight(t.airborne, delta)
		actor.set_motion(not t.airborne and v.length() > 0.12, v.length() / PlayerController.SPRINT_SPEED)
		actor.set_pose(lamp.rotation.x, t.crouch, Vector2(v.x, v.z), delta)
		lamp.position.y = float(actor.entry.h) * 0.73 * actor.scale.y

func _net_clear_remote() -> void:
	pending_interactions.clear()
	_rejoin_sent = false
	seat_by_conn.clear(); conn_by_seat.clear(); seat_tokens.clear(); seat_reserved.clear(); seat_departed.clear()
	my_seat = 1; my_token = ""; state_seq = 0; last_state_seq = -1
	for id in remote_players.keys():
		var n = remote_players[id]
		if is_instance_valid(n):n.queue_free()
	remote_players.clear()
	remote_targets.clear()
	remote_actors.clear()
	pending_stations.clear()
	pending_scares.clear()

func _net_event(sender:int,kind:String,text:String)->void:
	if kind == "rejoin" and net != null and net.is_host:
		_host_bind_seat(sender, text)
		return
	if kind == "seat_bind":
		var d = JSON.parse_string(text)
		if d is Dictionary and int(d.get("to", -1)) == int(net.my_id):
			my_seat = clampi(int(d.get("seat", 1)), 1, 4)
			my_token = str(d.get("token", ""))
			last_state_seq = maxi(last_state_seq, int(d.get("seq", -1)))
			if d.has("map"): _apply_seat_map(d["map"])
			if int(d.get("ch", -1)) == chapter and not _net_pending_state.is_empty():
				var st := _net_pending_state
				_net_pending_state = {}
				_net_apply_restore_state(st.get("data", {}))
		return
	if kind == "seat_map":
		_apply_seat_map(JSON.parse_string(text))
		return
	if kind.begins_with("shift_"):
		if kind == "shift_state" and not text.is_empty():
			var sd = JSON.parse_string(text)
			if sd is Dictionary and int(sd.get("seq", -1)) < last_state_seq: return
			if sd is Dictionary: last_state_seq = int(sd.get("seq", last_state_seq))
		shift.receive(seat_of(sender) if net != null and net.is_host else sender, kind, text)
		return
	if kind in ["profile","ping","pong","dismiss"]:
		_room_event(sender,kind,text)
		return
	if kind=="start":
		if sender != 1 or loading_busy or in_game: return
		character_panel.hide()
		changing_in_room = false
		if lobby_panel!=null:lobby_panel.hide()
		var ch_idx:=clampi(int(text) if text!="" else 0,0,1)
		_enter_with_loading(ch_idx)
	elif kind=="chapter" and sender == 1:
		_net_follow_chapter(text)
	elif kind=="leave":
		var me := str(int(net.get("my_id"))) if net!=null else ""
		if text!="" and text!=me:
			_show_subtitle("有队友离开了夜班")
	elif kind == "station" and sender == 1 and text.is_valid_int():
		var code := int(text)
		if code < 0 or code >= 6: return
		if loading_busy:
			if not pending_stations.has(code): pending_stations.append(code)
		elif in_game and code / 3 == chapter: _activate_station(code % 3)
	elif kind == "haunt" or kind == "haunt_request":
		if (kind == "haunt" and sender != 1) or (kind == "haunt_request" and not net.is_host): return
		if text.length() > 512: return
		var event = JSON.parse_string(text)
		if event is Dictionary and _valid_scare(event):
			if kind == "haunt_request" and event.kind == "cue" and event.msg != "behind": return
			if loading_busy:
				if pending_scares.size() < 24: pending_scares.append(event)
			elif in_game:
				_accept_scare(event)
	elif kind == "scare":
		if in_game: _play_face(text)
	elif kind=="subtitle":
		if text!="":_show_subtitle(text)

# 1.15：队友跟随房主切章（走同一套过场，不加“下一章”的双保险）。
func _net_follow_chapter(arg: String) -> void:
	if arg=="done":
		_net_show_done()
		return
	if net!=null and bool(net.get("is_host")):return
	var idx:=clampi(int(arg),0,1)
	if _transitioning or not in_game or chapter==idx:return
	_transitioning=true
	if player!=null:
		player.input_enabled=false
		player.release_mouse()
	if phone and deck!=null:deck.release_all()
	audio.set_heartbeat(0.0)
	_show_subtitle("后廊铁门已开 · 前往住院楼" if idx==1 else "白灯笼往住院楼飘去……",1.5)
	_carry_journal=journal_entries.duplicate(true)
	_carry_time=watch.time_of_day
	var session:=current_session
	await get_tree().create_timer(1.0).timeout
	if session!=current_session or not in_game:
		_transitioning=false
		return
	if pause_panel.visible:_resume()
	if journal_panel.visible:_close_journal()
	if doc_panel.visible:_close_doc()
	audio.stop_voice()
	await _enter_with_loading(idx)
	_transitioning=false

func _net_show_done() -> void:
	if not in_game:return
	shift.complete()
	_show_subtitle("后廊铁门已开 · 第一章完成")
	var session:=current_session
	await get_tree().create_timer(1.2).timeout
	if session!=current_session or not in_game:return
	if pause_panel.visible:_resume()
	journal_panel.hide()
	doc_title.text="第一章完成"
	doc_body.text="307 病房的值班钥匙打开了后廊铁门。\n\n连廊尽头是旧楼，白灯笼还亮着。下一章「医技楼」正在制作中。\n\n本次收集线索 " + str(journal_entries.size()) + " 条。"
	doc_panel.visible=true
	if player!=null:
		player.input_enabled=false
		player.release_mouse()

func my_seat_id() -> int:
	return my_seat if net != null and net.active and not net.is_host else 1

func seat_of(conn: int) -> int:
	if net == null or not net.active or not net.is_host: return conn
	return int(seat_by_conn.get(conn, 0))

func _seat_map_payload() -> Array:
	var out: Array = []
	for s in conn_by_seat:
		out.append([int(s), int(conn_by_seat[s])])
	return out

func _apply_seat_map(d) -> void:
	if not (d is Array or d is Dictionary): return
	conn_by_seat.clear()
	if d is Array:
		for pair in d:
			if pair is Array and pair.size() >= 2:
				conn_by_seat[int(pair[0])] = int(pair[1])
	else:
		for s in d: conn_by_seat[int(s)] = int(d[s])

func _seat_token(seat: int) -> String:
	return "%d-%d-%d" % [seat, Time.get_ticks_msec(), absi(hash(str(net.room_code) + "/" + str(seat) + "/" + str(Time.get_ticks_msec())))]

func _host_bind_seat(conn: int, token: String) -> void:
	if net == null or not net.active or not net.is_host: return
	var now := Time.get_ticks_msec()
	var seat := 0
	if token != "":
		for s in seat_tokens.keys():
			if str(seat_tokens[s]) == token and int(seat_reserved.get(s, 0)) > now:
				seat = int(s); break
	if seat == 0:
		conn_by_seat[1] = 1  # 房主固定席位 1
		for s in range(2, 5):
			if not conn_by_seat.has(s) and not seat_reserved.has(s):
				seat = s; break
	if seat == 0:
		net.send_event("seat_bind", "")
		return
	var old_conn := int(conn_by_seat.get(seat, 0))
	if old_conn != 0 and old_conn != conn:
		seat_by_conn.erase(old_conn)
		_remove_peer(old_conn)
	seat_by_conn[conn] = seat
	conn_by_seat[seat] = conn
	seat_reserved.erase(seat)
	seat_departed[seat] = false
	if str(seat_tokens.get(seat, "")) != token or str(seat_tokens.get(seat, "")) == "":
		seat_tokens[seat] = _seat_token(seat)
	state_seq += 1
	var bind := {"to": conn, "seat": seat, "token": str(seat_tokens[seat]), "seq": state_seq, "ch": chapter,
		"map": _seat_map_payload(), "hunt": "" if shift.hunter == null else shift.hunter.state,
		"haunt": shift.director != null and shift.director.double != null}
	net.send_event("seat_bind", JSON.stringify(bind))
	net.send_event("seat_map", JSON.stringify(_seat_map_payload()))
	if _net_pending_join.has(conn) or in_game:
		_net_peer_join(conn)

func _tick_seats() -> void:
	if net == null or not net.active or not net.is_host: return
	var now := Time.get_ticks_msec()
	for seat in seat_reserved.keys():
		if int(seat_reserved[seat]) <= now:
			seat_reserved.erase(seat)
			seat_tokens.erase(seat)
			if not bool(seat_departed.get(seat, false)):
				seat_departed[seat] = true
				shift.departed(int(seat))
			state_seq += 1
			net.send_event("seat_map", JSON.stringify(_seat_map_payload()))

func _net_cmd(cmd: String, arg: String) -> void:
	if cmd=="lobby_ch":
		_set_lobby_ch(int(arg))
	elif cmd=="lobby_cfg":
		var bits := arg.split("/",true,3)
		if bits.size() < 3: return
		var ver := int(bits[0])
		_set_lobby_ch(int(bits[1]))
		lobby_pace = clampi(int(bits[2]),0,2)
		shift.intensity = lobby_pace
		_update_lobby_pace()
		if ver != room_cfg_ver:
			room_cfg_ver = ver
			ready_for_shift = false
			lobby_cfg_hint = "配置已更新（" + (bits[3] if bits.size() > 3 else "房间设置改变") + "）：请重新准备"
			for id in profiles.keys():
				var d: Array = profiles[id]
				while d.size() < 5: d.append(0)
				d[2] = false
				profiles[id] = d
			_draw_team()
			_send_profile()

# 1.15：房主收到队友加入：在游戏中就把当前章节+世界快照发给他（中途加入对齐进度）。
func _net_peer_join(id: int) -> void:
	if loading_busy or (net != null and net.is_host and seat_by_conn.get(id, 0) == 0):
		_net_pending_join[id] = true
		return
	if not in_game or world==null or player==null:
		return
	var snap:=_world_snapshot()
	if snap.is_empty() or loading_busy:
		_net_pending_join[id]=true
		return
	snap.erase("pos");snap.erase("yaw");snap.erase("pitch")
	snap["seq"] = state_seq
	net.call("send_state_to",id,chapter,snap)
	_net_pending_join.erase(id)

func _net_state(ch: int, data: Dictionary) -> void:
	if lobby_panel!=null:lobby_panel.hide()
	if data.is_empty() or ch != chapter: return
	var seq := int(data.get("seq", -1))
	if seq >= 0 and seq < last_state_seq: return
	if loading_busy:
		_net_pending_state={"ch":ch,"data":data}
		return
	if in_game and chapter==ch and world!=null:
		_net_apply_restore_state(data)
		return
	await _enter_with_loading(clampi(ch,0,1),data)

func _net_apply_restore_state(d: Dictionary) -> void:
	if world==null or d.is_empty():return
	var seq := int(d.get("seq", -1))
	if seq >= 0 and seq < last_state_seq: return
	if seq >= 0: last_state_seq = seq
	var je=d.get("journal_entries",[])
	if je is Array:
		journal_entries.clear()
		for e in je:
			if e is Dictionary:
				journal_entries.append({"title":str(e.get("title","")),"text":str(e.get("text",""))})
	var ws=d.get("world",{})
	if not ws.is_empty() and world.has_method("import_state"):
		world.import_state(ws)
		if d.has("shift"): shift.apply(d.shift)
		if world.has_method("skip_intro"):world.skip_intro()
	if d.get("haunts", []) is Array:
		for h in d["haunts"]:
			if h is Dictionary and _valid_scare(h): _accept_scare(h)
	if d.has("time_of_day"):
		watch.time_of_day=clampf(float(d.get("time_of_day",watch.time_of_day)),0.0,86399.0)
		watch.last_second=-1
		watch.last_state=-1
		watch.tick(0,world)
	clue_label.text="线索 %02d" % journal_entries.size()
	_update_journal()

# 1.15：加载页结束后应用排队的房主快照，并把积压加入者补发一份状态。
func _net_after_enter() -> void:
	if net != null and net.active and net.is_host and shift.world != null:
		state_seq += 1
		net.send_event("shift_state",JSON.stringify(shift.snapshot()))
	if not _net_pending_state.is_empty():
		var st:=_net_pending_state
		_net_pending_state={}
		if int(st.get("ch",-1))==chapter:
			_net_apply_restore_state(st.get("data",{}))
	for code in pending_stations:
		if code / 3 == chapter: _activate_station(code % 3)
	pending_stations.clear()
	for event in pending_scares: _accept_scare(event)
	pending_scares.clear()
	if net==null or not bool(net.get("active")) or not bool(net.get("is_host")) or _net_pending_join.is_empty():
		return
	var snap:=_world_snapshot()
	if snap.is_empty():return
	snap.erase("pos");snap.erase("yaw");snap.erase("pitch")
	snap["seq"] = state_seq
	for id in _net_pending_join.keys():
		net.call("send_state_to",int(id),chapter,snap)
	_net_pending_join.clear()

func _net_relay_rejoined() -> void:
	# 1.29.2：WS 自动重连成功，重置一次性标记，让 _net_members 立刻用原 token 发 rejoin；
	# 房主按 _host_bind_seat 把 30 秒保留的席位绑回来，并补发带 seq 的世界快照。
	_rejoin_sent = false
	if room_status != null:
		room_status.text = "已重连回房间，正在恢复原席位与进度…"


func _net_host_left() -> void:
	_net_clear_remote()
	net_remote_event=false
	if in_game:
		back_to_menu(false)
	if lobby_panel!=null:lobby_panel.hide()
	if room_status!=null:room_status.text="房主已离开，房间已结束（重连入口已清除）"
	if room_label!=null:room_label.text="未加入房间"
	room_start.disabled = true
	previous_room = ""
	my_token = ""; my_seat = 1
	if multiplayer_panel!=null and menu!=null and menu.visible and not settings_panel.visible:
		multiplayer_panel.show()
	_refresh_continue()

func _net_members(code:String,ids:Array,host:bool)->void:
	var active_now:bool = net!=null and bool(net.get("active"))
	if ids.is_empty():
		_rejoin_sent = false
		profiles.clear()
		member_ids.clear()
		ping_ms = -1
		ready_for_shift = false
		for i in 4: team_stage.dress(i,"")
		if changing_in_room:
			character_panel.hide()
			changing_in_room = false
	elif in_game or loading_busy or active_now:
		var previous := member_ids
		member_ids = ids.duplicate()
		var now := Time.get_ticks_msec()
		for id in previous:
			if not member_ids.has(id):
				_remove_peer(id)
				if net != null and net.is_host:
					var seat := int(seat_by_conn.get(id, 0))
					seat_by_conn.erase(id)
					if seat > 0:
						conn_by_seat.erase(seat)
						seat_reserved[seat] = now + SEAT_KEEP_MS
						seat_departed[seat] = false
						state_seq += 1
		if net != null and net.is_host:
			net.send_event("seat_map", JSON.stringify(_seat_map_payload()))
			# 1.29 P0-03：人数跨过单/多人分界或操作员离开时清除未完成合闸，并告诉全队原因。
			if shift.world != null:
				var seats_now: Array = [1]
				for c in member_ids:
					var s: int = seat_of(int(c))
					if s > 0: seats_now.append(s)
				if (previous.size() > 1) != (member_ids.size() > 1):
					shift.reset_breaker("队员人数变化，未完成的合闸已清除，请重新操作。")
				elif shift.operator != 0 and not seats_now.has(shift.operator):
					shift.reset_breaker("操作员离开，未完成的合闸已清除。")
		elif active_now and ids.has(1) and not _rejoin_sent:
			_rejoin_sent = true
			net.send_event("rejoin", my_token)
	var relay:bool = active_now and str(net.get("mode"))=="relay"
	var direct:bool = active_now and str(net.get("mode"))=="direct"
	var addr:String = str(net.get("direct_addr")) if net!=null else ""
	if room_label!=null:
		if code!="":room_label.text="房间   "+code
		elif direct:room_label.text="直连   "+addr
		else:room_label.text="未加入房间"
	if room_status!=null:
		if relay:
			room_status.text=("异地房间 %s · %d/4 人 · 把房间号发给朋友即可加入" % [code,ids.size()]) if ids.size()>0 else "正在连接异地房间…"
		elif code!="":room_status.text="夜班值班中  %d/4 人"%ids.size()
		elif direct:room_status.text="让队友输入本机 IP：%s  ·  %d/4 人" % [addr,ids.size()]
		else:room_status.text="跨网络联机：房主点「创建异地房间」，朋友输入 6 位房间号加入"
	if room_start!=null:
		if not host and ids.has(1) and (relay or direct):
			previous_mode = net.mode
			previous_room = code if relay else addr
		room_start.disabled = previous_room.is_empty() or active_now
	# 有成员 = 已建房/已加入，自动切到值班室等候页；已在游戏中（联机中途有人进出）只更新状态，不弹大厅。
	if lobby_panel!=null:
		if ids.size()>0 and not in_game and not loading_busy:
			_refresh_lobby(code,ids,host)
			if not lobby_panel.visible:
				lobby_panel.show()
				multiplayer_panel.hide()
		elif lobby_panel.visible:
			lobby_panel.hide()

func _net_room(msg:String)->void:
	if room_status!=null:room_status.text=msg
	if lobby_panel!=null and lobby_panel.visible and lobby_status!=null:
		lobby_status.text=msg

func start_game(mode: int, progress:=Callable(), restore:Dictionary={}) -> void:
	if phone:deck.release_all()
	shift.stop()
	current_session+=1
	menu.visible = false
	settings_panel.visible = false
	multiplayer_panel.visible = false
	hud.visible = true
	doc_panel.visible = false
	journal_panel.visible = false
	audio.set_ambient(ambient_choice)
	pause_panel.hide()
	prompt_bg.hide();focus_ring.hide()

	# 章节世界缓存：两个章节各自只构建一次；切章时隐藏旧世界、停掉其 _process。
	# 返回同一章不会重建；切到另一章再切回来也无需重走 45s 级构建。
	for k in worlds:
		var oldw=worlds[k]
		if is_instance_valid(oldw):
			oldw.visible=false
			oldw.process_mode=Node.PROCESS_MODE_DISABLED
	if world != null and chapter != mode:
		# 切换章节：拆掉第一人称手部层与玩家，旧世界保留在缓存里。
		if player != null:
			player.get_parent().remove_child(player)
			player.queue_free()
			player = null
		if hands_rect != null and is_instance_valid(hands_rect):
			hands_rect.queue_free()
			hands_rect = null
		if phone:
			# 手机内存优先：切章时释放旧章节，只保留当前世界；存档会保存线进度。
			var old_ch:=chapter
			if worlds.has(old_ch):
				var ow=worlds[old_ch]
				if ow!=null and is_instance_valid(ow):ow.queue_free()
				worlds.erase(old_ch)
	chapter = mode
	if not worlds.has(mode):
		var nw:Node3D = Chapter2World.new() if chapter == 1 else Chapter1World.new()
		if phone and progress.is_valid():nw.visible=false
		nw.process_mode=Node.PROCESS_MODE_DISABLED
		world_root.add_child(nw)
		await nw.setup(audio, {
			"doc": _on_doc,
			"prompt": _on_prompt,
			"scare": _on_scare,
			"clear": _on_clear,
			"narrate": _on_narrate,
			"observe": _on_observe
		}, progress)
		nw.equipment.build(nw, chapter)
		worlds[mode]=nw
	world=worlds[mode]
	world.visible=true
	if player == null:
		if progress.is_valid():await progress.call(92,"准备随身物品")
		player = PlayerController.new()
		var cam := Camera3D.new()
		cam.name = "Camera3D"
		cam.fov = VS.fov
		if phone:cam.far=60.0
		cam.near = 0.06
		var sl := SpotLight3D.new()
		sl.name = "SpotLight3D"
		sl.light_color = Color(1.0, 0.92, 0.78)
		sl.light_energy = 5.0
		sl.spot_angle = 37.0
		sl.spot_range = 30.0
		cam.add_child(sl)
		player.add_child(cam)
		world_root.add_child(player)
		player.setup(world, audio)
		var hands := TextureRect.new()
		hands.texture = player.hand_view.get_texture()
		hands.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hands.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.get_node("UI").add_child(hands)
		hud.get_node("UI").move_child(hands,0)
		_full(hands)
		hands_rect = hands
		player.flash_changed.connect(_flash_state)
		if progress.is_valid():
			player.input_enabled=false
			await progress.call(96,"开启住院楼照明" if chapter == 1 else "开启门诊楼照明")
	world.reset_game()
	world.horror.share = _share_figure
	world.horror.request_cue = _request_cue
	world.horror.request_double = _request_double
	world.calls.on_press = _press_station
	played_scares.clear()
	active_haunts.clear()
	pending_scares.clear()
	deferred_face = ""
	last_face_ms = -10000
	_narrate_queue.clear()
	narrated_ids.clear()
	journal_entries.clear()
	# 1.14：跨章过场把上一章的线索板带进新章节。
	if not _carry_journal.is_empty():
		for e in _carry_journal:
			if e is Dictionary:
				journal_entries.append({"title":str(e.get("title","")),"text":str(e.get("text",""))})
		_carry_journal=[]
	clue_label.text="线索 %02d" % journal_entries.size()
	player.set_flash(false)
	player.spawn(world.spawn_pos, world.spawn_yaw)
	if not restore.is_empty():
		_apply_restore(restore)
	watch.reset(world)
	if not restore.is_empty():
		watch.time_of_day=clampf(float(restore.get("time_of_day",watch.time_of_day)),0.0,86399.0)
		watch.last_second=-1
		watch.last_state=-1
		watch.tick(0,world)
		clue_label.text="线索 %02d"%journal_entries.size()
	elif _carry_time >= 0.0:
		# 1.14：过场进入下一章时接着上一章的夜班时钟走。
		watch.time_of_day=_carry_time
		watch.last_second=-1
		watch.last_state=-1
		_carry_time=-1.0
		watch.tick(0,world)
	_update_journal()
	player.input_enabled = true
	in_game = true
	shift.begin(world)
	if restore.has("shift"): shift.apply(restore.shift)
	world.process_mode=Node.PROCESS_MODE_INHERIT
	if not restore.is_empty():
		_update_location()
	for args in pending_interactions:
		_net_interact.callv(args)
	pending_interactions.clear()
	last_room_cell=Vector2i(-1,-1)
	_update_location()
	_last_vp=Vector2.ZERO
	_layout()
	VS.apply(self)
	_show_subtitle("左摇杆移动 · 右侧滑动看 · 手电/调查在右下，⋯ 展开更多" if phone else "空格  跳跃    /    E  调查    /    按住 Tab 使用鼠标")

func back_to_menu(save_it:bool=true) -> void:
	if save_it:_save_now()
	_narrate_queue.clear()
	audio.stop_actions()
	audio.stop_voice()
	# 1.15：联机中回菜单 = 关闭连接，由房间成员变更通知队友。
	if net!=null and bool(net.get("active")):
		net.call("close")
	_net_clear_remote()
	net_remote_event=false
	if lobby_panel!=null:lobby_panel.hide()
	_net_pending_join.clear()
	_net_pending_state.clear()
	shift.stop()
	current_session+=1
	_transitioning=false
	_carry_journal=[]
	_carry_time=-1.0
	pause_panel.hide()
	if world!=null:
		world.process_mode=Node.PROCESS_MODE_DISABLED
		world.visible=false
	in_game = false
	flash_rect.color.a=0
	if player != null:
		if phone:deck.release_all()
		player.input_enabled = false
		player.release_mouse()
	audio.set_ambient(false)
	hud.visible = false
	menu.visible = true
	_refresh_continue()

# ========================= 自动存档 / 继续夜班 =========================
func _world_snapshot()->Dictionary:
	if world==null or player==null or not in_game:return {}
	if not world.staged.is_empty():return {}
	if not world.has_method("export_state"):return {}
	return {
		"version":SAVE_VERSION,
		"chapter":chapter,
		"pos":[player.global_position.x,player.global_position.z],
		"yaw":player.yaw,"pitch":player.pitch,
		"journal_entries":journal_entries.duplicate(true),
		"world":world.export_state(),
		"shift":shift.snapshot(),
		"haunts":active_haunts.values(),
		"time_of_day":watch.time_of_day
	}

# 1.29 P0-05：临时文件 + 重解析 + 上一份有效备份，避免强退/写一半损坏存档。
const SAVE_BACKUP := "user://nightward_save.bak"
const SAVE_TMP := "user://nightward_save.tmp"

func _valid_save_dict(d) -> bool:
	if not (d is Dictionary): return false
	var dd: Dictionary = d
	if int(dd.get("version", 0)) != SAVE_VERSION: return false
	if not (dd.get("world") is Dictionary): return false
	if int(dd.get("chapter", -1)) not in [0, 1]: return false
	if not (dd.get("pos") is Array) or dd["pos"].size() < 2: return false
	if not (dd.get("journal_entries") is Array): return false
	return true

func _atomic_save(d: Dictionary) -> bool:
	var text := JSON.stringify(d)
	if not _valid_save_dict(JSON.parse_string(text)): return false
	var tmp := FileAccess.open(SAVE_TMP, FileAccess.WRITE)
	if tmp == null: return false
	tmp.store_string(text)
	tmp.close()
	# 关闭后重新解析，确认落盘的临时文件完整。
	var rf := FileAccess.open(SAVE_TMP, FileAccess.READ)
	if rf == null: return false
	var reread = JSON.parse_string(rf.get_as_text())
	rf.close()
	if not _valid_save_dict(reread): return false
	# 用上一份有效主存档覆盖备份（只有校验通过才覆盖）。
	if FileAccess.file_exists(SAVE_PATH):
		var cur := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if cur != null:
			var cur_txt := cur.get_as_text()
			cur.close()
			if _valid_save_dict(JSON.parse_string(cur_txt)):
				var bak := FileAccess.open(SAVE_BACKUP, FileAccess.WRITE)
				if bak != null:
					bak.store_string(cur_txt)
					bak.close()
	var out := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if out == null: return false
	out.store_string(text)
	out.close()
	var vf := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var ok := vf != null and _valid_save_dict(JSON.parse_string(vf.get_as_text()))
	if vf != null: vf.close()
	if not ok and FileAccess.file_exists(SAVE_BACKUP):
		var bf := FileAccess.open(SAVE_BACKUP, FileAccess.READ)
		if bf != null:
			var btxt := bf.get_as_text()
			bf.close()
			var restore := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
			if restore != null:
				restore.store_string(btxt)
				restore.close()
	return ok

func _save_now()->void:
	# 1.15：联机进度不写入单人存档（避免单机「继续夜班」读到联机状态）。
	if net!=null and bool(net.get("active")):return
	if shift.blocked():return
	var d:=_world_snapshot()
	if d.is_empty():return
	if _atomic_save(d): has_save=true

func _read_save()->Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):return {}
	var f:=FileAccess.open(SAVE_PATH,FileAccess.READ)
	if f==null:return {}
	var txt:=f.get_as_text()
	f.close()
	var parsed=JSON.parse_string(txt)
	if _valid_save_dict(parsed): return parsed
	# 主存档损坏：恢复上一份有效备份并提示。
	if FileAccess.file_exists(SAVE_BACKUP):
		var b:=FileAccess.open(SAVE_BACKUP,FileAccess.READ)
		if b!=null:
			var btxt:=b.get_as_text(); b.close()
			var bd=JSON.parse_string(btxt)
			if _valid_save_dict(bd):
				var w:=FileAccess.open(SAVE_PATH,FileAccess.WRITE)
				if w!=null: w.store_string(btxt); w.close()
				if subtitle!=null: _show_subtitle("存档损坏，已恢复上一次有效备份。",4.5)
				return bd
	return {}

func _clear_save()->void:
	var dir:=DirAccess.open("user://")
	if dir!=null:
		for fn in ["nightward_save.json", "nightward_save.bak", "nightward_save.tmp"]:
			if FileAccess.file_exists("user://"+fn): dir.remove(fn)
	has_save=false

func _refresh_continue() -> void:
	var d := _read_save()
	has_save = not d.is_empty()
	start_button.text = "开始夜班"
	menu_frame.get_node("Intensity").text = "异象频率 · " + ["仅剧情","标准","密集"][shift.intensity]
	if has_save:
		start_button.text = "继续夜班 · " + ("住院楼" if int(d.get("chapter", 0)) == 1 else "门诊楼")

func _apply_restore(d:Dictionary)->void:
	var wstate:Dictionary=d.get("world",{})
	if not wstate.is_empty() and world.has_method("import_state"):
		world.import_state(wstate)
	if world.has_method("skip_intro"):
		world.skip_intro()
	journal_entries.clear()
	var je=d.get("journal_entries",[])
	if je is Array:
		for e in je:
			if e is Dictionary:
				journal_entries.append({"title":str(e.get("title","")),"text":str(e.get("text",""))})
	var pp=d.get("pos",[])
	if pp is Array and pp.size()>=2:
		var px:=float(pp[0]); var pz:=float(pp[1])
		if not world.is_blocked(px,pz):
			player.global_position=Vector3(px,0.0,pz)
	player.yaw=float(d.get("yaw",world.spawn_yaw))
	player.pitch=clampf(float(d.get("pitch",0.0)),-1.25,1.25)
	if player.camera!=null:
		player.camera.rotation=Vector3(player.pitch,player.yaw,0.0)
	_update_journal()

func _on_doc(title: String, text: String) -> void:
	if net_remote_event:
		if title=="双锁 · 封存病案" or title.ends_with(" · 锁着"):return
		journal_entries.append({"title": title, "text": text})
		clue_label.text = "线索 %02d" % journal_entries.size()
		_update_journal()
		return
	watch.tick(0,world)
	audio.set_heartbeat(0.0)
	prompt_bg.hide();focus_ring.hide()
	doc_title.text = title
	doc_body.text = text
	doc_body.scroll_to_line(0)
	doc_panel.visible = true
	if player != null:
		if phone:deck.release_all()
		player.input_enabled = false
		player.release_mouse()
	if title=="双锁 · 封存病案" or title.ends_with(" · 锁着"):return
	journal_entries.append({"title": title, "text": text})
	clue_label.text = "线索 %02d" % journal_entries.size()
	_update_journal()
	_save_now()

func _close_doc() -> void:
	doc_panel.visible = false
	if in_game and player != null:
		player.input_enabled = true
		player.mouse_capture()
	_drain_narrate()

func _open_journal() -> void:
	if shift.blocked() or shift.console.visible: return
	if pause_panel.visible or doc_panel.visible or _transitioning or not world.staged.is_empty():return
	audio.set_heartbeat(0.0)
	prompt_bg.hide();focus_ring.hide()
	journal_panel.visible = true
	journal_panel.get_node("Panel/Scroll").scroll_vertical=0
	if player != null:
		if phone:deck.release_all()
		player.input_enabled = false
		player.release_mouse()

func _close_journal() -> void:
	journal_panel.visible = false
	if in_game and player != null:
		player.input_enabled = true
		player.mouse_capture()

func _update_location()->void:
	var c:Vector2i=world.cell_of(player.global_position.x,player.global_position.z)
	if c==last_room_cell:return
	last_room_cell=c
	chapter_label.text=world.region_of(c)

func _on_prompt(t: String) -> void:
	if net_remote_event:return
	_update_location()
	if t.is_empty():
		prompt_bg.hide();focus_ring.hide()
		return
	var cam:Camera3D=player.camera
	var screen:=cam.unproject_position(world.aim_point)
	focus_ring.visible=not cam.is_position_behind(world.aim_point) and Rect2(18,82,1244,603).has_point(screen)
	focus_ring.position=screen
	var row:=126.0 if focus_ring.visible and screen.y>488 and screen.y<614 else 538.0
	var pfs:=22 if phone else 17
	var phgt:=54 if phone else 44
	if prompt_bg.visible and prompt_label.text==t:
		prompt_bg.position.y=row-8.0 if phone else row
		return
	prompt_label.add_theme_color_override("font_color",Color("ffcc89") if t.begins_with("已锁") else U.PAPER)
	prompt_label.text=t
	var w:=ceilf(screen_font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,pfs).x)+8
	prompt_label.size.x=w
	prompt_bg.size=Vector2(w+(72 if phone else 68),phgt)
	prompt_bg.position=Vector2(roundf((1280-w-(72 if phone else 68))/2),row-8.0 if phone else row)
	prompt_bg.show()

# 调查动作已由 net_session 转发。房主决定有效步骤，避免同时按铃时进度分叉。
func _press_station(index: int, flags: Dictionary) -> void:
	var calls = world.calls
	if not calls.can_press(index, flags):
		if not net_remote_event:
			audio.at("lock", calls.stations[index].pos, 0.6)
			_show_subtitle("夜班记录已归档" if flags.has("night_call_2") else calls.next_step(flags))
		return
	if net != null and net.active:
		if not net.is_host: return
		net.send_event("station", str(chapter * 3 + index))
	_activate_station(index)

func _activate_station(index: int) -> void:
	var calls = world.calls
	var station: Dictionary = calls.stations[index]
	if world.flags.has(station.id): return
	world.flags[station.id] = true
	calls.refresh(world.flags)
	audio.at("bell", station.pos, 0.9)
	world.horror_flicker(station.pos, 2.2, true)
	if index == 2:
		var story: Array = calls.STORIES[chapter]
		journal_entries.append({"title":story[0], "text":story[1]})
		clue_label.text = "线索 %02d" % journal_entries.size()
		_update_journal()
		_show_subtitle("新档案 · " + story[0] + "    打开线索板查看")
	else:
		_show_subtitle(calls.next_step(world.flags), 5.0)
	if net == null or not net.active or net.is_host:
		var pos: Vector3 = station.node.position + station.node.basis.z * 3.0
		pos.y = 0
		world.horror.apparition(pos, station.node.rotation.y + PI, 8.0)
	_save_now()

# 所有客户端都能发现异常。房主按章节和触发点去重后广播，接收端只播放。
func _request_cue(cue: String) -> void:
	if cue != "behind" and net != null and net.active and not net.is_host: return
	_request_scare("cue", cue, Vector3.ZERO, 0, 0)

func _request_double() -> void:
	_request_scare("double", "", Vector3(13.5,0,0), PI/2, 8.0)

func _share_figure(pos: Vector3, yaw: float, ttl: float) -> void:
	_request_scare("figure", "", pos, yaw, ttl)

func _on_scare(msg: String, pos: Variant = null) -> void:
	if not in_game or player == null: return
	if pos == null:
		_request_scare("face", msg, Vector3.ZERO, 0, 0)
	else:
		var offset: Vector3 = player.global_position - pos
		_request_scare("shock", msg, pos, atan2(offset.x, offset.z), 5.0)

func _request_scare(kind: String, msg: String, pos: Vector3, yaw: float, ttl: float) -> void:
	var event := {"ch":chapter, "kind":kind, "msg":msg, "x":pos.x, "z":pos.z, "yaw":yaw, "ttl":ttl}
	if net != null and net.active and not net.is_host:
		net.send_event("haunt_request", JSON.stringify(event))
	else:
		_accept_scare(event)

func _valid_scare(event: Dictionary) -> bool:
	if event.get("kind") not in ["figure","face","shock","double","cue"] or not event.get("msg") is String: return false
	for key in ["ch","x","z","yaw","ttl"]:
		if typeof(event.get(key)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(event[key]): return false
	return absf(event.x) <= 64 and absf(event.z) <= 64 and event.ttl >= 0 and event.ttl <= 15

func _accept_scare(event: Dictionary) -> void:
	if not in_game or world == null or int(event.ch) != chapter: return
	var pos := Vector3(event.x, 0, event.z)
	var eid := int(event.get("eid", 0))
	var t0 := int(event.get("t0", 0))
	if eid == 0 and (net == null or not net.active or net.is_host):
		haunt_eid += 1
		eid = haunt_eid
		t0 = Time.get_ticks_msec()
		event["eid"] = eid
		event["t0"] = t0
	var key := str(event.kind) + (str(event.msg) if event.kind != "figure" else "%.2f/%.2f" % [pos.x,pos.z])
	if eid > 0:
		# 按房主分配的事件编号去重；迟到者只播剩余阶段；保留旧去重表供既有回归读取。
		if active_haunts.has(eid) or active_haunts.size() >= 64: return
		var elapsed := maxf(0.0, float(Time.get_ticks_msec() - t0) * 0.001)
		var remain := clampf(float(event.ttl) - elapsed, 0.0, 15.0)
		if remain <= 0.25: return
		event["ttl"] = remain
		active_haunts[eid] = {"ch": chapter, "t0": t0, "ttl": remain,
			"kind": str(event.kind), "x": pos.x, "z": pos.z}
		played_scares[key] = true
	else:
		if played_scares.has(key) or played_scares.size() >= 64: return
		played_scares[key] = true
	if event.kind == "double":
		if chapter != 1: return
		if net == null or not net.active or net.is_host:
			event.skin = player.char_id if remote_actors.is_empty() else remote_actors.values().pick_random().char_id
		elif not event.get("skin") is String or CharacterRoster.find(event.skin).is_empty(): return
	if net != null and net.active and net.is_host and not bool(event.get("_sent", false)):
		event["_sent"] = true
		net.send_event("haunt", JSON.stringify(event))
	if event.kind == "cue":
		net_remote_event = true
		world.horror.play_cue(event.msg, world, player.camera)
		net_remote_event = false
		return
	if event.kind == "double":
		world.horror.corridor_double(event.skin)
		world.horror_flicker(Vector3(7, 3, 0), 2.1, false)
		_show_subtitle("交班本上说，这一层今晚没有人接班。", 4.0)
		return
	if event.kind == "figure":
		world.horror.watcher(pos, event.yaw, clampf(event.ttl, 2.5, 12.0), true, eid)
		audio.at("sc_whoosh", pos + Vector3.UP, 0.55, 150)
		world.horror_flicker(pos + Vector3.UP * 2.9, 1.7, false)
		return
	if event.kind == "shock":
		world.show_scare(pos, event.yaw)
	_play_face(event.msg)

func _play_face(msg: String) -> void:
	if doc_panel.visible or journal_panel.visible or pause_panel.visible or loading_busy:
		deferred_face = msg
		return
	if player != null: player.add_tension(0.30)
	# 1.20：贴脸时刻再叠一层 lostwave 冲击音（低频冲击 + 高频刮擦），比单独一声尖叫更有分量。
	if audio != null and audio.has_method("scare_cue"):
		audio.scare_cue("sc_stinger1" if randi() % 2 == 0 else "sc_stinger2", 0.72)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color:a", 0.75, 0.05)
	tw.tween_property(flash_rect, "color:a", 0.0, 0.22)
	_face_slam()
	if msg != "":
		_show_subtitle(msg)

# 贴脸全屏鬼脸：瞬时怼到镜头前，抖四下后猛然撤走；配独立尖叫 stinger 与手机震动。
func _face_slam() -> void:
	var now := Time.get_ticks_msec()
	if now - last_face_ms < 2600: return
	last_face_ms = now
	face_index = (face_index + 1) % face_textures.size()
	scare_face.texture = face_textures[face_index]
	audio.scream()
	VS.haptic(90)
	if face_tween != null and face_tween.is_valid(): face_tween.kill()
	scare_shade.color = Color(0, 0, 0, 0.90)
	scare_face.show()
	scare_face.position = Vector2.ZERO
	scare_face.rotation = 0.0
	scare_face.scale = Vector2(1.30, 1.30)
	scare_face.modulate = Color(1.0, 0.96, 0.94, 1.0)
	var tw := create_tween()
	face_tween = tw
	tw.tween_property(scare_face, "scale", Vector2(1.04, 1.04), 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in 4:
		tw.tween_callback(_face_jolt)
		tw.tween_interval(0.052)
	tw.tween_property(scare_face, "scale", Vector2(1.17, 1.17), 0.52)
	tw.tween_property(scare_face, "modulate:a", 0.0, 0.24)
	tw.parallel().tween_property(scare_shade, "color:a", 0.0, 0.12)
	tw.tween_callback(_face_hide)

func _face_jolt() -> void:
	scare_face.position = Vector2(randf_range(-16, 16), randf_range(-11, 11))
	scare_face.rotation = deg_to_rad(randf_range(-0.9, 0.9))

func _face_hide() -> void:
	scare_face.hide()
	scare_face.modulate = Color(1, 1, 1, 1)
	scare_face.position = Vector2.ZERO
	scare_face.rotation = 0.0
	scare_shade.color.a = 0.0

func _on_clear() -> void:
	if shift.finished: return
	if _transitioning:
		return
	# 1.15 联机：切章与结算由房主裁决，队友只跟随 "chapter" 事件，不被自己的本地交互触发。
	if net!=null and bool(net.get("active")) and not bool(net.get("is_host")):
		return
	if chapter == 0:
		# 1.14：序章通关不再停在结算页，自动过加载页进入第一章 · 住院楼（不用重开游戏）。
		_transitioning = true
		if net!=null and bool(net.get("active")) and bool(net.get("is_host")):
			net.call("send_event","chapter","1")
		_show_subtitle("后廊铁门已开 · 前往住院楼")
		if player != null:
			player.input_enabled = false
			player.release_mouse()
		if phone and deck != null:
			deck.release_all()
		audio.set_heartbeat(0.0)
		var session:=current_session
		await get_tree().create_timer(1.0).timeout
		if session!=current_session or not in_game:
			_transitioning=false
			return
		if pause_panel.visible:_resume()
		if journal_panel.visible:_close_journal()
		if doc_panel.visible:_close_doc()
		if player != null:
			player.input_enabled=false
			player.release_mouse()
		_show_subtitle("白灯笼往住院楼飘去……", 1.5)
		_carry_journal=journal_entries.duplicate(true)
		_carry_time=watch.time_of_day
		await get_tree().create_timer(1.4).timeout
		if session!=current_session or not in_game:
			_transitioning=false
			return
		audio.stop_voice()
		await _enter_with_loading(1)
		_transitioning=false
		return
	shift.complete()
	_show_subtitle("后廊铁门已开 · 第一章完成" if chapter == 1 else "铁门已开 · 本章完成")
	if net!=null and bool(net.get("active")) and bool(net.get("is_host")):
		net.call("send_event","chapter","done")
	var session:=current_session
	await get_tree().create_timer(1.2).timeout
	if session!=current_session or not in_game:return
	if pause_panel.visible:_resume()
	journal_panel.hide()
	doc_title.text = "第一章完成" if chapter == 1 else "本章完成"
	doc_body.text = "307 病房的值班钥匙打开了后廊铁门。\n\n连廊尽头是旧楼，白灯笼还亮着。下一章「医技楼」正在制作中。\n\n本次收集线索 " + str(journal_entries.size()) + " 条。"
	doc_panel.visible = true
	player.input_enabled = false
	player.release_mouse()

func _show_subtitle(t: String, hold: float = 3.6) -> void:
	if subtitle_tween:subtitle_tween.kill()
	subtitle.text=t
	var sfs:=22 if phone else 18
	var w:=ceilf(screen_font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sfs).x)+56
	w=minf(w,1240.0)
	subtitle_bg.position=Vector2(roundf((1280-w)*0.5),616 if phone else 622)
	subtitle_bg.size.x=w
	subtitle.size.x=w
	subtitle_bg.modulate.a=0.0
	subtitle_bg.show()
	subtitle_tween=create_tween()
	subtitle_tween.tween_property(subtitle_bg,"modulate:a",1.0,0.2)
	subtitle_tween.tween_interval(maxf(1.2, hold))
	subtitle_tween.tween_property(subtitle_bg,"modulate:a",0.0,0.4)
	subtitle_tween.tween_callback(subtitle_bg.hide)

# 1.12 旁白：带语音的剧情指引；正在看档案时先排队，收起档案后再读。
func _on_narrate(id: String) -> void:
	if not in_game or net_remote_event:return
	if Narration.text(id)=="":return
	if doc_panel.visible:
		if _narrate_queue.size()<6:_narrate_queue.append(id)
		return
	_play_narration(id)

func _play_narration(id: String) -> void:
	var text:String=Narration.text(id)
	if text=="":return
	narrated_ids.append(id)
	audio.play_voice(id)
	print("[NARR] ", id, " voice=", audio.voice_player != null and audio.voice_player.playing)
	var hold:=4.6
	if audio.voice_player!=null and audio.voice_player.playing and audio.voice_player.stream!=null:
		hold=audio.voice_player.stream.get_length()+0.5
	_show_subtitle(text,hold)
	if net!=null and bool(net.get("active")):
		net.call("send_event","subtitle",text)

func _drain_narrate() -> void:
	if not in_game or doc_panel.visible or _narrate_queue.is_empty():return
	var id:String=_narrate_queue.pop_front()
	_play_narration(id)

# 1.12 旁白观察：非线索类物件不再弹整页档案，只用一行内心独白字幕。
func _on_observe(text: String) -> void:
	if not in_game or text=="":return
	if doc_panel.visible:return
	_show_subtitle(text,3.4)
	# 1.15：本地触发的观察旁白广播给队友；远端事件只显示不回播（避免回声）。
	if net!=null and bool(net.get("active")) and not net_remote_event:
		net.call("send_event","subtitle",text)

func _update_journal()->void:
	var list:VBoxContainer=journal_panel.get_node("Panel/Scroll/List")
	for node in list.get_children():
		list.remove_child(node)
		node.queue_free()
	if journal_entries.is_empty():
		var empty:=Label.new()
		empty.text="暂无线索\n\n靠近物品，按右侧调查按钮。" if phone else "暂无线索\n\n靠近可调查的物品，按 E 或鼠标左键查看。"
		empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y=314
		empty.add_theme_font_size_override("font_size",22 if phone else 19)
		empty.add_theme_color_override("font_color",U.INK)
		list.add_child(empty)
	for i in range(journal_entries.size()-1,-1,-1):
		var e:Dictionary=journal_entries[i]
		for is_title in [true,false]:
			var row:=Label.new()
			row.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			row.text=("%02d    /    %s"%[i+1,e["title"]]) if is_title else str(e["text"])
			row.add_theme_font_size_override("font_size",26 if (is_title and phone) else (22 if is_title else (23 if phone else 19)))
			row.add_theme_constant_override("line_spacing",8 if phone else 6)
			row.add_theme_color_override("font_color",Color("882b20") if is_title else U.INK)
			list.add_child(row)
		var rule:=ColorRect.new()
		rule.color=Color("8f826866")
		rule.custom_minimum_size.y=1
		list.add_child(rule)

func _unhandled_input(event:InputEvent)->void:
	if loading_busy or _transitioning:return
	if event.is_action_pressed("ui_cancel"):
		if not in_game:
			chapter_panel.hide()
			if character_panel.visible: character_page._close()
			settings_panel.hide()
			multiplayer_panel.hide()
		elif doc_panel.visible:_close_doc()
		elif journal_panel.visible:_close_journal()
		elif pause_panel.visible:_resume()
		else:_pause()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if not in_game:
			if not lobby_panel.visible and not character_panel.visible and not multiplayer_panel.visible and not settings_panel.visible and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
				_start_or_continue()
			return
		if pause_panel.visible:return
		if event.keycode==KEY_E and doc_panel.visible:_close_doc()
		elif event.keycode==KEY_J:
			if journal_panel.visible:_close_journal()
			elif not doc_panel.visible:_open_journal()
