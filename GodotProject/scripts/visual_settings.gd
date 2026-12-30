extends RefCounted

# 运行时画质设置：帧率 / 抗锯齿 / 阴影 / 环境光效。
# 配置存 user://visual.cfg，手机端可按自己喜好把画质开到与电脑端一致。
const CFG_PATH := "user://visual.cfg"
const FPS_VALUES := [30, 45, 60, 0]
const AA_MSAA := [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED,
	Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const SHADOW_ATLAS := [1024, 1024, 2048]
const FOG_DENSITY := [0.016, 0.011, 0.009]
const SPEED_SCALE := [0.68, 0.85, 1.0]
# 手机端画质档位对应的 3D 渲染分辨率倍率（0.72 约等于 720p 档，节省填充率）。
const RES_SCALE_PHONE := [0.72, 0.82, 0.90, 1.0, 1.0]
const FOV_MIN := 60.0
const FOV_MAX := 82.0
# 暗部保底：按环境光效三档给出最低环境光；1.12 整体压暗，暗部交给手电与指示灯。
const AMBIENT_FLOOR := [0.36, 0.30, 0.26]
const EXPOSURE_FLOOR := 0.95

static var fps: int = 30
static var aa: int = 0
static var shadow: int = 1
static var fx: int = 0
static var speed: int = 2
# 手机触控 / 手感项（PC 也可用，但默认保持桌面习惯）。
static var look_sens: float = 1.0
static var fov: float = 74.0
static var invert_y: bool = false
static var left_handed: bool = false
static var vibration: bool = true
# 1.34：低性能手机可关掉主菜单动态氛围（浮尘 / 人影 / 镜头微移 / 隐藏事件）。
static var static_background: bool = false
static var loaded := false

static func _defaults() -> void:
	var phone := preload("res://scripts/touch_deck.gd").wanted()
	fps = 30 if phone else 0
	aa = 1 if phone else 2
	shadow = 1 if phone else 2
	fx = 0 if phone else 2
	speed = 0 if phone else 2
	look_sens = 1.0
	fov = 74.0
	invert_y = false
	left_handed = false
	vibration = true
	static_background = false

static func load_cfg() -> void:
	if loaded: return
	loaded = true
	_defaults()
	var c := ConfigFile.new()
	if c.load(CFG_PATH) != OK: return
	fps = int(c.get_value("visual", "fps", fps))
	aa = clampi(int(c.get_value("visual", "aa", aa)), 0, AA_MSAA.size() - 1)
	shadow = clampi(int(c.get_value("visual", "shadow", shadow)), 0, SHADOW_ATLAS.size() - 1)
	fx = clampi(int(c.get_value("visual", "fx", fx)), 0, FOG_DENSITY.size() - 1)
	speed = clampi(int(c.get_value("visual", "speed", speed)), 0, SPEED_SCALE.size() - 1)
	look_sens = clampf(float(c.get_value("touch", "look_sens", look_sens)), 0.4, 2.2)
	fov = clampf(float(c.get_value("touch", "fov", fov)), FOV_MIN, FOV_MAX)
	invert_y = bool(c.get_value("touch", "invert_y", invert_y))
	left_handed = bool(c.get_value("touch", "left_handed", left_handed))
	vibration = bool(c.get_value("touch", "vibration", vibration))
	static_background = bool(c.get_value("menu", "static_background", static_background))

static func save_menu(n_static: bool) -> void:
	static_background = n_static
	save_cfg(fps, aa, shadow, fx, speed)

static func save_cfg(n_fps: int, n_aa: int, n_shadow: int, n_fx: int, n_speed: int = -1) -> void:
	fps = n_fps
	aa = clampi(n_aa, 0, AA_MSAA.size() - 1)
	shadow = clampi(n_shadow, 0, SHADOW_ATLAS.size() - 1)
	fx = clampi(n_fx, 0, FOG_DENSITY.size() - 1)
	if n_speed >= 0: speed = clampi(n_speed, 0, SPEED_SCALE.size() - 1)
	loaded = true
	var c := ConfigFile.new()
	c.set_value("visual", "fps", fps)
	c.set_value("visual", "aa", aa)
	c.set_value("visual", "shadow", shadow)
	c.set_value("visual", "fx", fx)
	c.set_value("visual", "speed", speed)
	c.set_value("touch", "look_sens", look_sens)
	c.set_value("touch", "fov", fov)
	c.set_value("touch", "invert_y", invert_y)
	c.set_value("touch", "left_handed", left_handed)
	c.set_value("touch", "vibration", vibration)
	c.set_value("menu", "static_background", static_background)
	c.save(CFG_PATH)

static func save_touch(n_sens: float, n_fov: float, n_invert: bool, n_left: bool, n_vibe: bool) -> void:
	look_sens = clampf(n_sens, 0.4, 2.2)
	fov = clampf(n_fov, FOV_MIN, FOV_MAX)
	invert_y = n_invert
	left_handed = n_left
	vibration = n_vibe
	save_cfg(fps, aa, shadow, fx, speed)

static func phone() -> bool:
	return preload("res://scripts/touch_deck.gd").wanted()

static func haptic(ms: int) -> void:
	if ms > 0 and vibration and phone():
		Input.vibrate_handheld(ms)

# 全局项随时可改；世界相关的灯与环境在世界构建后由 start_game 再调用一次。
static func apply(game) -> void:
	load_cfg()
	var benchmark: bool = "--benchmark" in OS.get_cmdline_user_args()
	Engine.max_fps = 0 if benchmark else fps
	var vp: Viewport = game.get_viewport()
	if vp != null:
		if phone():
			# 手机：靠渲染分辨率档位换取帧率，默认关闭昂贵的 MSAA。
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = RES_SCALE_PHONE[clampi(aa, 0, RES_SCALE_PHONE.size() - 1)]
		else:
			vp.msaa_3d = AA_MSAA[aa]
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
			vp.scaling_3d_scale = 1.0
		vp.positional_shadow_atlas_size = SHADOW_ATLAS[shadow]
	if game.get("player") != null and is_instance_valid(game.player):
		if game.player.camera != null:
			game.player.camera.fov = fov
	if game.world == null: return
	for l in game.world.find_children("*", "Light3D", true, false):
		if not l.has_meta("vs_shadow"): l.set_meta("vs_shadow", l.shadow_enabled)
		var base: bool = bool(l.get_meta("vs_shadow"))
		l.shadow_enabled = base if shadow > 0 else false
		l.shadow_blur = 0.8 if shadow >= 2 else 0.0
	var envs: Array = game.world.find_children("*", "WorldEnvironment", true, false)
	if envs.is_empty(): return
	var e: Environment = envs[0].environment
	if e == null: return
	e.ambient_light_energy = maxf(e.ambient_light_energy, AMBIENT_FLOOR[fx])
	e.tonemap_exposure = maxf(e.tonemap_exposure, EXPOSURE_FLOOR)
	# Mobile 渲染器不支持 SSAO / SSR / 体积雾，跳过以免刷无效警告；
	# Forward+ 下这三档与电脑端默认完全一致。
	# 运行时 get_setting("renderer/rendering_method") 返回 null，改用与 world 一致的
	# 手机端口径（touch_deck.wanted）：手机端工程即 Mobile 渲染器。
	var forward: bool = not preload("res://scripts/touch_deck.gd").wanted()
	if forward:
		e.volumetric_fog_enabled = fx >= 2
		e.ssao_enabled = fx >= 1
		e.ssr_enabled = fx >= 2
	e.glow_enabled = true
	e.fog_density = FOG_DENSITY[fx]
	e.volumetric_fog_ambient_inject = 0.16
