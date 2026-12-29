extends RefCounted
class_name TextureGen

static func _img(w: int, h: int, col: Color) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(col)
	return im

static func _noise(im: Image, amount: int, strength: float) -> void:
	var w := im.get_width(); var h := im.get_height()
	for i in amount:
		var x := randi() % w
		var y := randi() % h
		var dark := randf() > 0.45
		var c := im.get_pixel(x, y)
		var d := randf() * strength
		if dark:
			c = c.darkened(d)
		else:
			c = c.lightened(d * 0.45)
		im.set_pixel(x, y, c)

static func _blotch(im: Image, cx: float, cy: float, r: float, col: Color, alpha: float) -> void:
	var w := im.get_width(); var h := im.get_height()
	var x0 := maxi(0, int(cx - r)); var x1 := mini(w - 1, int(cx + r))
	var y0 := maxi(0, int(cy - r)); var y1 := mini(h - 1, int(cy + r))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x - cx, y - cy).length() / r
			if d < 1.0:
				var a := (1.0 - d) * (1.0 - d) * alpha
				im.set_pixel(x, y, im.get_pixel(x, y).lerp(col, a))

static func floor_tex() -> ImageTexture:
	var im := _img(512, 512, Color(0.10, 0.11, 0.10))
	var s := 128
	for j in 4:
		for i in 4:
			var v := 0.15 + randf() * 0.06
			var c := Color(v, v + 0.012, v - 0.006)
			im.fill_rect(Rect2i(i * s + 3, j * s + 3, s - 6, s - 6), c)
			# 缝隙高光
			im.fill_rect(Rect2i(i * s + 3, j * s + 3, s - 6, 2), c.lightened(0.12))
	for i in 16:
		_blotch(im, randf() * 512, randf() * 512, 25 + randf() * 55, Color(0.03, 0.05, 0.04), 0.5)
	_noise(im, 14000, 0.16)
	return ImageTexture.create_from_image(im)

static func wall_tex() -> ImageTexture:
	var im := _img(512, 512, Color(0.32, 0.32, 0.28))
	# 青灰墙裙
	im.fill_rect(Rect2i(0, 320, 512, 192), Color(0.14, 0.21, 0.19))
	im.fill_rect(Rect2i(0, 312, 512, 8), Color(0.26, 0.32, 0.28))
	im.fill_rect(Rect2i(0, 506, 512, 6), Color(0.09, 0.12, 0.11))
	# 霉斑
	for i in 34:
		_blotch(im, randf() * 512, randf() * 340, 18 + randf() * 65, Color(0.10, 0.13, 0.09), 0.42)
	# 柔和竖向水渍（用椭圆晕染替代硬边黑线，避免误看成穿模）
	for i in 14:
		var x := randf() * 512.0
		var y := 40.0 + randf() * 200.0
		_blotch(im, x, y, 10.0 + randf() * 18.0, Color(0.16, 0.19, 0.16), 0.22)
		_blotch(im, x, y + 45.0, 8.0 + randf() * 14.0, Color(0.16, 0.19, 0.16), 0.16)
	_noise(im, 14000, 0.10)
	return ImageTexture.create_from_image(im)

static func ceiling_tex() -> ImageTexture:
	var im := _img(512, 512, Color(0.18, 0.18, 0.16))
	for i in range(0, 512, 128):
		im.fill_rect(Rect2i(i, 0, 3, 512), Color(0.10, 0.10, 0.09))
		im.fill_rect(Rect2i(0, i, 512, 3), Color(0.10, 0.10, 0.09))
	for i in 12:
		_blotch(im, randf() * 512, randf() * 512, 28 + randf() * 70, Color(0.06, 0.06, 0.05), 0.55)
	_noise(im, 9000, 0.12)
	return ImageTexture.create_from_image(im)

static func wood_tex(base: Color = Color(0.26, 0.16, 0.11)) -> ImageTexture:
	var im := _img(256, 256, base)
	for i in 70:
		var y := randi() % 256
		var c := base.darkened(randf() * 0.35)
		im.fill_rect(Rect2i(0, y, 256, 1 + randi() % 3), c)
	_noise(im, 3000, 0.12)
	return ImageTexture.create_from_image(im)

static func red_cloth_tex() -> ImageTexture:
	var im := _img(256, 256, Color(0.38, 0.08, 0.07))
	for i in 50:
		var y := randi() % 256
		im.fill_rect(Rect2i(0, y, 256, 1 + randi() % 2), Color(0.20, 0.03, 0.03))
	_noise(im, 4000, 0.1)
	return ImageTexture.create_from_image(im)

static func paper_tex(title: String = "病历") -> ImageTexture:
	var im := _img(256, 340, Color(0.84, 0.77, 0.62))
	im.fill_rect(Rect2i(0, 0, 256, 42), Color(0.52, 0.12, 0.10))
	im.fill_rect(Rect2i(16, 62, 224, 1), Color(0.62, 0.55, 0.42))
	for i in 11:
		im.fill_rect(Rect2i(16, 86 + i * 22, 224, 1), Color(0.66, 0.59, 0.46))
	_noise(im, 5000, 0.1)
	return ImageTexture.create_from_image(im)

static func talisman_tex() -> ImageTexture:
	var im := _img(128, 320, Color(0.84, 0.68, 0.34))
	im.fill_rect(Rect2i(8, 8, 112, 304), Color(0.84, 0.68, 0.34))
	for x in range(8, 120):
		im.set_pixel(x, 8, Color(0.55, 0.10, 0.08))
		im.set_pixel(x, 311, Color(0.55, 0.10, 0.08))
	for y in range(8, 312):
		im.set_pixel(8, y, Color(0.55, 0.10, 0.08))
		im.set_pixel(119, y, Color(0.55, 0.10, 0.08))
	# 朱砂符线
	im.fill_rect(Rect2i(62, 24, 4, 272), Color(0.56, 0.10, 0.08))
	for i in 5:
		var y := 48 + i * 48
		im.fill_rect(Rect2i(34, y, 60, 4), Color(0.56, 0.10, 0.08))
		im.fill_rect(Rect2i(44 + i * 3, y + 12, 40, 3), Color(0.56, 0.10, 0.08))
	_noise(im, 1800, 0.12)
	return ImageTexture.create_from_image(im)

static func sign_tex(title: String, sub: String = "", accent: Color = Color(0.86, 0.68, 0.38)) -> ImageTexture:
	var im := _img(512, 160, Color(0.07, 0.11, 0.10))
	for x in range(6, 506):
		im.set_pixel(x, 6, accent); im.set_pixel(x, 153, accent)
	for y in range(6, 154):
		im.set_pixel(6, y, accent); im.set_pixel(505, y, accent)
	# 标牌用纯几何边框 + 中央朱砂印记，避免依赖字体渲染
	var accent2 := Color(0.94, 0.88, 0.76)
	for x in range(220, 292):
		im.set_pixel(x, 78, accent2)
		im.set_pixel(x, 79, accent2)
	for y in range(60, 98):
		im.set_pixel(220, y, accent2)
		im.set_pixel(291, y, accent2)
	return ImageTexture.create_from_image(im)

# ===== 医院建筑专用程序化 PBR 贴图 =====

# 90 年代医院青绿釉面墙裙砖（150x150mm，带砖缝、釉面高光与霉斑）
static func hospital_tile_tex() -> ImageTexture:
	var im := _img(512, 512, Color(0.24, 0.42, 0.38))
	var s := 128
	for j in 4:
		for i in 4:
			var v := 0.90 + randf() * 0.16
			var c := Color(0.25 * v, 0.43 * v, 0.39 * v)
			im.fill_rect(Rect2i(i * s + 2, j * s + 2, s - 4, s - 4), c)
			# 釉面上缘高光 / 下缘暗边
			im.fill_rect(Rect2i(i * s + 2, j * s + 2, s - 4, 3), c.lightened(0.16))
			im.fill_rect(Rect2i(i * s + 2, j * s + s - 5, s - 4, 3), c.darkened(0.14))
			# 砖缝
			im.fill_rect(Rect2i(i * s, j * s, 2, s), Color(0.13, 0.18, 0.16))
			im.fill_rect(Rect2i(i * s, j * s, s, 2), Color(0.13, 0.18, 0.16))
	for i in 26:
		_blotch(im, randf() * 512, randf() * 512, 16 + randf() * 46, Color(0.08, 0.13, 0.10), 0.28)
	_noise(im, 9000, 0.07)
	return ImageTexture.create_from_image(im)

# 矿棉板吊顶（600x600mm，带 T 型龙骨、针孔吸音纹与霉斑）
static func dropped_ceiling_tex() -> ImageTexture:
	var im := _img(512, 512, Color(0.62, 0.63, 0.59))
	var s := 128
	for j in 4:
		for i in 4:
			var v := 0.92 + randf() * 0.12
			im.fill_rect(Rect2i(i * s + 3, j * s + 3, s - 6, s - 6), Color(0.62 * v, 0.63 * v, 0.59 * v))
	# 龙骨（十字压条）
	for i in range(0, 512, s):
		im.fill_rect(Rect2i(i, 0, 5, 512), Color(0.34, 0.36, 0.34))
		im.fill_rect(Rect2i(0, i, 512, 5), Color(0.34, 0.36, 0.34))
		im.fill_rect(Rect2i(i + 1, 0, 1, 512), Color(0.72, 0.74, 0.71))
		im.fill_rect(Rect2i(0, i + 1, 512, 1), Color(0.72, 0.74, 0.71))
	# 针孔吸音纹
	for y in range(8, 512, 8):
		for x in range(8, 512, 8):
			if (x + y) % 16 == 0:
				im.set_pixel(x, y, Color(0.42, 0.43, 0.40))
	for i in 18:
		_blotch(im, randf() * 512, randf() * 512, 22 + randf() * 64, Color(0.24, 0.23, 0.19), 0.32)
	_noise(im, 7000, 0.06)
	return ImageTexture.create_from_image(im)

# 老式水磨石地面（带铜条分格与磨损）
static func terrazzo_tex(base: Color = Color(0.56, 0.57, 0.52)) -> ImageTexture:
	var im := _img(512, 512, base)
	for i in 11000:
		var x := randi() % 512
		var y := randi() % 512
		var d := randf()
		var c := base.darkened(0.28 + d * 0.30) if randf() > 0.45 else base.lightened(d * 0.22)
		im.set_pixel(x, y, c)
		if randf() > 0.72:
			im.set_pixel((x + 1) % 512, y, c)
	for i in range(0, 512, 256):
		im.fill_rect(Rect2i(i, 0, 3, 512), Color(0.38, 0.34, 0.24))
		im.fill_rect(Rect2i(0, i, 512, 3), Color(0.38, 0.34, 0.24))
	for i in 16:
		_blotch(im, randf() * 512, randf() * 512, 24 + randf() * 60, Color(0.18, 0.20, 0.17), 0.28)
	_noise(im, 6000, 0.08)
	return ImageTexture.create_from_image(im)

# 科室牌（带真实中文文字，使用 Label3D 时无需此图；此处作金属底板刻度）
static func plaque_tex(accent: Color) -> ImageTexture:
	# 90 年代医院标准科室牌：白底 + 青绿边框 + 左侧色条
	var im := _img(512, 160, Color(0.16, 0.36, 0.32))
	im.fill_rect(Rect2i(10, 10, 492, 140), Color(0.91, 0.91, 0.86))
	im.fill_rect(Rect2i(10, 10, 24, 140), accent)
	im.fill_rect(Rect2i(10, 10, 492, 3), Color(0.72, 0.74, 0.68))
	_noise(im, 3200, 0.045)
	return ImageTexture.create_from_image(im)

# 泛黄病历纸（带表头、横线、红色印章框）
static func chart_tex() -> ImageTexture:
	var im := _img(256, 340, Color(0.86, 0.81, 0.67))
	im.fill_rect(Rect2i(10, 10, 236, 320), Color(0.90, 0.85, 0.72))
	im.fill_rect(Rect2i(20, 22, 216, 26), Color(0.68, 0.18, 0.14))
	for i in 11:
		im.fill_rect(Rect2i(24, 66 + i * 22, 208, 1), Color(0.62, 0.56, 0.44))
	# 红印章
	for x in range(172, 222):
		im.set_pixel(x, 276, Color(0.65, 0.14, 0.11))
		im.set_pixel(x, 316, Color(0.65, 0.14, 0.11))
	for y in range(276, 317):
		im.set_pixel(172, y, Color(0.65, 0.14, 0.11))
		im.set_pixel(221, y, Color(0.65, 0.14, 0.11))
	_noise(im, 5000, 0.09)
	return ImageTexture.create_from_image(im)

# 旧红布（带竖向褶皱明暗与磨损）
static func drape_tex() -> ImageTexture:
	var im := _img(256, 256, Color(0.46, 0.08, 0.07))
	for x in range(256):
		var fold := sin(float(x) * TAU / 26.0) * 0.10 + sin(float(x) * TAU / 9.0) * 0.03
		var c := Color(0.48 + fold, 0.085 + fold * 0.25, 0.075 + fold * 0.2)
		im.fill_rect(Rect2i(x, 0, 1, 256), c)
	for i in 12:
		_blotch(im, randf() * 256, randf() * 256, 14 + randf() * 28, Color(0.16, 0.03, 0.03), 0.35)
	_noise(im, 5000, 0.10)
	return ImageTexture.create_from_image(im)

static func elevator_panel_tex() -> ImageTexture:
	var im := _img(256, 420, Color(0.11, 0.12, 0.13))
	im.fill_rect(Rect2i(20, 20, 216, 82), Color(0.03, 0.04, 0.05))
	var btns := ["4F", "3F", "2F", "1F", "B1"]
	for i in btns.size():
		var y := 140 + i * 54
		var red := (i == 0 or i == 4)
		var bc := Color(0.21, 0.23, 0.24)
		if red:
			bc = Color(0.55, 0.10, 0.08)
		im.fill_rect(Rect2i(106, y - 20, 44, 40), bc)
		if red:
			for a in range(24):
				var ang := a * TAU / 24.0
				im.set_pixel(int(128 + cos(ang) * 26), int(y + sin(ang) * 26), Color(0.9, 0.25, 0.18))
	return ImageTexture.create_from_image(im)
