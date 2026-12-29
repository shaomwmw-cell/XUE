extends RefCounted
const PAPER=Color("f3ead4")
const MUTED=Color("b7bdb2")
const RED=Color("a33229")
const TEAL=Color("88c9bd")
const DARK=Color("101c1df5")
const INK=Color("302a22")

static func face(book:=false)->SystemFont:
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["KaiTi","STKaiti","SimSun","serif"]) if book else PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","sans-serif"])
	return font

static func style(bg:Color,border:=Color.TRANSPARENT,pad:=0,radius:=3)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=bg
	s.border_color=border
	s.set_border_width_all(1 if border.a>0 else 0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s

static func put(parent:Node,node:Control,x:float,y:float,w:float,h:float)->void:
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)

static func rect(parent:Node,x:float,y:float,w:float,h:float,col:Color)->ColorRect:
	var a:=ColorRect.new()
	a.color=col
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	put(parent,a,x,y,w,h)
	return a

static func label(parent:Node,txt:String,x:float,y:float,w:float,h:float,px:int,col:=PAPER,align:=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var a:=Label.new()
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	a.text=txt
	a.add_theme_font_size_override("font_size",px)
	a.add_theme_color_override("font_color",col)
	a.horizontal_alignment=align
	a.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	put(parent,a,x,y,w,h)
	return a

static func button(parent:Node,txt:String,x:float,y:float,w:float,h:float,primary:=false,px:=19)->Button:
	var b:=Button.new()
	b.text=txt
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",px)
	for state in ["normal","hover","pressed","focus"]:
		var bg:=RED if primary else Color("0c181ad9")
		var line:=Color("ce6455") if primary else Color("aec3b251")
		match state:
			"hover":bg=Color("bc3f32") if primary else Color("2b4544")
			"pressed":bg=Color("7e211a") if primary else Color("152725")
			"focus":
				bg=Color.TRANSPARENT
				line=Color("f5da98")
		b.add_theme_stylebox_override(state,style(bg,line))
		b.add_theme_color_override("font_"+state+"_color",PAPER)
	b.add_theme_color_override("font_color",PAPER)
	put(parent,b,x,y,w,h)
	return b

static func icon(parent:Node,kind:String,x:float,y:float,col:=PAPER)->Control:
	var a:=Control.new()
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	put(parent,a,x,y,24,24)
	a.draw.connect(func():
		match kind:
			"cross":
				a.draw_rect(Rect2(8,0,8,24),col)
				a.draw_rect(Rect2(0,8,24,8),col)
			"play":
				a.draw_colored_polygon(PackedVector2Array([Vector2(6,3),Vector2(21,12),Vector2(6,21)]),col)
			"pause":
				for i in [6,15]:a.draw_rect(Rect2(i,5,3,14),col)
			"torch":
				a.draw_polyline(PackedVector2Array([Vector2(3,16),Vector2(11,8),Vector2(11,5),Vector2(14,2),Vector2(22,10),Vector2(19,13),Vector2(16,13),Vector2(8,21),Vector2(3,16)]),col,1.65,true)
				a.draw_line(Vector2(11,6),Vector2(18,13),col,1.65,true)
			"book":
				a.draw_rect(Rect2(4,3,16,18),col,false,1.6,true)
				a.draw_line(Vector2(8,3),Vector2(8,21),col,1.5)
				a.draw_line(Vector2(11,9),Vector2(17,9),col,1.5)
			"target":
				a.draw_circle(Vector2(12,12),3,Color("111717a1"))
				a.draw_circle(Vector2(12,12),1.8,col)
			"audio":
				a.draw_arc(Vector2(12,13),9,PI,TAU,28,col,1.8,true)
				for i in [2,17]:a.draw_rect(Rect2(i,12,5,8),col)
			"arrow":
				a.draw_polyline(PackedVector2Array([Vector2(8,5),Vector2(15,12),Vector2(8,19)]),col,1.8,true)
			"pulse":
				a.draw_polyline(PackedVector2Array([Vector2(0,12),Vector2(6,12),Vector2(9,6),Vector2(12,19),Vector2(15,9),Vector2(17,12),Vector2(24,12)]),col,1.8,true)
	)
	return a

static func keycap(parent:Node,txt:String,x:float,y:float,w:=28)->void:
	var a:=label(parent,txt,x,y,w,24,14,PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	a.add_theme_stylebox_override("normal",style(Color("faf6da13"),Color("f0e9d27d"),0,3))

static func panel(parent:Node,x:float,y:float,w:float,h:float,bg:=DARK)->Panel:
	var a:=Panel.new()
	put(parent,a,x,y,w,h)
	a.add_theme_stylebox_override("panel",style(bg,Color("d1d7c540")))
	return a

