extends Node
## 全局：颜色 / 字体 / 导航 / 小工具
## 视觉语言（方舟派）：冷黑分层底 + 香槟金渐变 + 青色只给可交互
##                    + 单侧大倒角面板 + 浮雕双线 + 信息小件 + 三层纹理底

# ── 色板：三色分工 ───────────────────────────────────────────────────────
## 金 = 主强调（标题 / 关键数值 / 选中态）；渐变 ebc874 → d0af62 → 947d54
const GOLD := Color("ebc874")
const GOLD_DIM := Color("d0af62")
const GOLD_DEEP := Color("947d54")
const GOLD_HOT := Color("f2d79a")    ## 金的更亮档（悬停 / 按压 / 高亮）
## 青 = 交互（按钮描边 / 可点击项 / hover / focus / 选中底）。绝不用作正文文字色
const CYAN := Color("11cfa9")
const CYAN_DEEP := Color("122521")
## 红 = 只在警示 / 危险 / 扣血
const ALERT := Color("bd2d48")
const DANGER := Color("9a2e21")
const WARN_INK := Color("fff0d6")
const WARN_PLATE := Color("451923")
const SECONDARY_TEXT := Color("b9c6d4")

const TEXT := Color("e9e7e2")        ## 正文
const DIM := Color("8d95a1")         ## 副信息
const DIM2 := Color("5d6673")        ## 更弱的副信息
const BG := Color("080a0c")          ## 页面底色
const PANEL := Color("11141a")       ## 面板
const PANEL2 := Color("171b22")      ## 浮起面板
const RAISED := Color("171b22")      ## 浮起面板（别名，语义化用）
const LINE := Color(1, 1, 1, 0.08)   ## 1px 外描边
const LINE2 := Color(1, 1, 1, 0.16)  ## 悬停档描边
const HI := Color("e6e6e4")          ## 顶部内高光色
const RED := Color("cd4a5f")
const GREEN := Color("6fbf8f")
const BLUE_NUM := Color("ebc874")    ## 数字统一走香槟金（关键数值）
const BLUE := Color("d0af62")        ## 次级数值文字

const SUIT_COLOR := {
	"S": Color("7fb2f0"),
	"H": Color("f28aa8"),
	"D": Color("f0a95e"),
	"C": Color("6fd08c"),
}

const TouchButton := preload("res://Scripts/TouchButton.gd")
const TapTarget := preload("res://Scripts/TapTarget.gd")

func touch_ui() -> bool:
	return OS.has_feature("mobile") or "--touch-ui" in OS.get_cmdline_user_args()

var _touch_ids: Dictionary = {}

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_touch_ids[event.index] = true
		else:
			_touch_ids.erase(event.index)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_touch_ids.clear()

func touch_count() -> int:
	return _touch_ids.size()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func bind_tap(target: Control, action: Callable, passive_decoration := true) -> void:
	TapTarget.new().attach(target, action, passive_decoration)

func inside_scroll(control: Control) -> bool:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false

func scroll() -> ScrollContainer:
	var container := ScrollContainer.new()
	if touch_ui():
		container.scroll_deadzone = 10
		# ScrollContainer reserves the theme minimum, even when the bar control
		# has a larger custom minimum. Give the track its actual touch width.
		for bar: ScrollBar in [container.get_v_scroll_bar(), container.get_h_scroll_bar()]:
			var track := bar.get_theme_stylebox("scroll").duplicate() as StyleBox
			var axis := SIDE_LEFT if bar is VScrollBar else SIDE_TOP
			var opposite := SIDE_RIGHT if bar is VScrollBar else SIDE_BOTTOM
			track.set_content_margin(axis, maxf(7.0, track.get_content_margin(axis)))
			track.set_content_margin(opposite, maxf(7.0, track.get_content_margin(opposite)))
			bar.add_theme_stylebox_override("scroll", track)
	return container

## Grow a dialog to its content, then scroll within the available viewport.
func fit_scroll(content: Control, reserve_height: float) -> ScrollContainer:
	var pane := scroll()
	pane.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.follow_focus = true
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.add_child(content)
	var resize := func():
		if pane.is_inside_tree():
			pane.custom_minimum_size.y = minf(content.get_combined_minimum_size().y,
				maxf(64.0, pane.get_viewport_rect().size.y - reserve_height))
	content.minimum_size_changed.connect(resize)
	pane.ready.connect(func():
		pane.get_viewport().size_changed.connect(resize)
		resize.call())
	pane.tree_exiting.connect(func(): pane.get_viewport().size_changed.disconnect(resize))
	return pane

var main: Node = null
var _gradient_cache := {}

func goto(screen: String, args: Dictionary = {}) -> void:
	if main:
		main.show_screen(screen, args)

## 把字符串里的阿拉伯数字染成金色（BBCode）
func num(s: String) -> String:
	var out := ""
	var i := 0
	while i < s.length():
		var ch := s[i]
		if ch >= "0" and ch <= "9":
			var j := i
			while j < s.length() and s[j] >= "0" and s[j] <= "9":
				j += 1
			out += "[color=#" + GOLD.to_html(false) + "]" + s.substr(i, j - i) + "[/color]"
			i = j
		else:
			out += ch
			i += 1
	return out

## 面板样式：硬边直角（radius 参数保留但不再产生圆角）+ 1px 发丝描边 + 投影
## 浮雕（顶部内高光 / 右侧内暗影）交给 App.emboss()/App.deco()，StyleBoxFlat 只有单色描边
func panel_style(alpha: float = 1.0, border: Color = LINE, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL.r, PANEL.g, PANEL.b, alpha)
	sb.border_color = border
	sb.anti_aliasing = true
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.shadow_color = Color(0, 0, 0, 0.30)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

## 渐变缓存：同一组色带供背景、按钮分隔线、进度条复用。
func _gradient_texture(colors: PackedColorArray, end: Vector2) -> GradientTexture2D:
	var key := [colors, end]
	if _gradient_cache.has(key):
		return _gradient_cache[key]
	var grad := Gradient.new()
	grad.colors = colors
	var stops := PackedFloat32Array()
	for i in colors.size():
		stops.append(float(i) / float(colors.size() - 1))
	grad.offsets = stops
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_to = end
	tex.width = 256 if end.x != 0.0 else 1
	tex.height = 256 if end.y != 0.0 else 1
	_gradient_cache[key] = tex
	return tex

## 仅用于装饰，不抢鼠标或改变容器的最小尺寸。
func gradient_rect(colors: PackedColorArray, end: Vector2 = Vector2.DOWN) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _gradient_texture(colors, end)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func gradient_rule(colors: PackedColorArray, height: int = 2) -> Control:
	var r := gradient_rect(colors, Vector2.RIGHT)
	r.custom_minimum_size.y = height
	return r

func gradient_box(colors: PackedColorArray) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = _gradient_texture(colors, Vector2.RIGHT)
	return sb

# ── 切角面板 ────────────────────────────────────────────────────────────
## 形状语言：按钮一律硬边直角；切角只给面板与卡片，且是**单侧大倒角**（右上或右下）
## 描边做成浮雕双线：1px 外描边 + 顶部内高光 + 右侧内暗影 + 下方假投影
class ChamferBox extends PanelContainer:
	enum Corner { NONE, TOP_RIGHT, BOTTOM_RIGHT }

	var fill := Color(0, 0, 0, 0)
	var fill_end := Color(0, 0, 0, 0)
	var line := Color(1, 1, 1, 0.08)
	var hot := Color(0, 0, 0, 0)      ## 悬停/选中描边色（alpha 为 0 = 不变色）
	var press_fill := Color(0, 0, 0, 0)
	var accent := Color(0, 0, 0, 0)   ## 左侧彩色竖条
	var accent_w := 3.0
	var cut := 28
	var corner := Corner.TOP_RIGHT
	var line_w := 1.0
	var emboss := 0.85                ## 顶部内高光强度（0 = 不画）
	var shade := 0.55                 ## 右侧/底部内暗影
	var shadow := 0.0                 ## 假投影强度（0 = 不画）
	var marks_arm := 0.0              ## L 形角括号臂长（0 = 不画）
	var marks_reg := false            ## 左下注册角标
	var marks_ruler := false          ## 上缘刻度尺
	var _over := false
	var _down := false
	var _over_t := 0.0

	func _init(pad: int = 0) -> void:
		var se := StyleBoxEmpty.new()
		se.set_content_margin_all(pad)
		add_theme_stylebox_override("panel", se)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
		mouse_entered.connect(func() -> void: set_over(true))
		mouse_exited.connect(func() -> void: set_over(false))

	## 悬停淡入淡出（150ms）
	func set_over(on: bool) -> void:
		if _over == on:
			return
		_over = on
		if hot.a <= 0.0:
			return
		if not is_inside_tree():
			_over_t = 1.0 if on else 0.0
			queue_redraw()
			return
		var from_t := _over_t
		var to_t := 1.0 if on else 0.0
		var setter := func(v: float) -> void:
			_over_t = v
			queue_redraw()
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_method(setter, from_t, to_t, 0.15)

	func set_down(on: bool) -> void:
		if _down == on:
			return
		_down = on
		queue_redraw()

	func hue() -> Color:
		if hot.a <= 0.0:
			return line
		return line.lerp(hot, _over_t)

	func _poly(w: float, h: float, c: float) -> PackedVector2Array:
		if corner == Corner.BOTTOM_RIGHT and c >= 1.0:
			return PackedVector2Array([
				Vector2(0.5, 0.5), Vector2(w - 0.5, 0.5), Vector2(w - 0.5, h - c),
				Vector2(w - c, h - 0.5), Vector2(0.5, h - 0.5),
			])
		if corner == Corner.TOP_RIGHT and c >= 1.0:
			return PackedVector2Array([
				Vector2(0.5, 0.5), Vector2(w - c, 0.5), Vector2(w - 0.5, c),
				Vector2(w - 0.5, h - 0.5), Vector2(0.5, h - 0.5),
			])
		return PackedVector2Array([
			Vector2(0.5, 0.5), Vector2(w - 0.5, 0.5),
			Vector2(w - 0.5, h - 0.5), Vector2(0.5, h - 0.5),
		])

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		var c := clampf(float(cut), 0.0, minf(w, h) * 0.5 - 1.0)
		var pts := _poly(w, h, c)
		# 假投影：两层下移的暗色填充，被本体盖住后只在下方留一圈软边
		if shadow > 0.0:
			for i in 2:
				var off := 2.0 + float(i) * 2.0
				var sp := PackedVector2Array()
				for p in pts:
					sp.append(p + Vector2(0, off))
				draw_colored_polygon(sp, Color(0, 0, 0, shadow * (0.55 if i == 0 else 0.22)))
		if _down and press_fill.a > 0.0:
			draw_colored_polygon(pts, press_fill)
		elif fill.a > 0.0:
			if fill_end.a > 0.0:
				var colors := PackedColorArray()
				for p in pts:
					colors.append(fill.lerp(fill_end, p.y / h))
				draw_polygon(pts, colors)
			else:
				draw_colored_polygon(pts, fill)
		if accent.a > 0.0:
			draw_line(Vector2(1.5, c + 1.0), Vector2(1.5, h - 1.5), accent, accent_w)
		# 浮雕双线
		if emboss > 0.0:
			var top_r := w - 1.0
			if corner == Corner.TOP_RIGHT and c >= 1.0:
				top_r = w - c - 0.5
			draw_line(Vector2(1.0, 1.5), Vector2(top_r, 1.5), Color(HI.r, HI.g, HI.b, emboss), line_w)
			draw_line(Vector2(1.5, 1.0), Vector2(1.5, h - 1.0), Color(1, 1, 1, emboss * 0.10), line_w)
			if corner == Corner.BOTTOM_RIGHT and c >= 1.0:
				draw_line(Vector2(w - 1.5, 1.0), Vector2(w - 1.5, h - c), Color(0, 0, 0, shade), line_w)
			else:
				draw_line(Vector2(w - 1.5, c + 0.5), Vector2(w - 1.5, h - 1.5), Color(0, 0, 0, shade), line_w)
			draw_line(Vector2(1.0, h - 1.5), Vector2(w - 1.0, h - 1.5), Color(0, 0, 0, shade * 0.7), line_w)
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, hue(), line_w, true)
		# ── 小件（画在边框内侧的留白里，不会压到内容）
		if marks_arm > 0.0:
			var a := marks_arm
			var i := 8.0
			var bc := Color(1, 1, 1, 0.40)
			draw_line(Vector2(i, i), Vector2(i + a, i), bc, 1.0)
			draw_line(Vector2(i, i), Vector2(i, i + a), bc, 1.0)
			draw_line(Vector2(w - i, h - i), Vector2(w - i - a, h - i), bc, 1.0)
			draw_line(Vector2(w - i, h - i), Vector2(w - i, h - i - a), bc, 1.0)
		if marks_reg:
			var rp := 6.0
			var ri := 15.0
			draw_rect(Rect2(ri, h - ri - rp, rp, rp), Color(1, 1, 1, 0.25), false, 1.0)
		if marks_ruler:
			var rc := Color(1, 1, 1, 0.16)
			var x := 10.0
			var end := w - (maxf(c, 10.0) if corner == Corner.TOP_RIGHT else 10.0)
			while x < end:
				draw_line(Vector2(x, 3.0), Vector2(x, 6.0), rc, 1.0)
				x += 8.0

## 切角面板：内容直接加在返回的容器里。默认右上角单侧切 28px
func chamfer_card(cut: int = 28, fill_alpha: float = 0.86, border: Color = LINE,
		accent: Color = Color(0, 0, 0, 0), pad: int = 16) -> Control:
	var cb := ChamferBox.new(pad)
	cb.cut = cut
	cb.corner = ChamferBox.Corner.TOP_RIGHT
	cb.fill = Color(PANEL.r, PANEL.g, PANEL.b, fill_alpha)
	cb.line = border
	cb.accent = accent
	cb.emboss = 0.85
	cb.shadow = 0.45
	cb.mouse_filter = Control.MOUSE_FILTER_PASS
	return cb

## 自定义垂直渐变的面板；颜色画在切角形状内，内容仍由容器布局。
func vgrad_panel(top: Color, bottom: Color, border: Color = LINE,
		pad: int = 12, cut: int = 0, accent: Color = Color.TRANSPARENT) -> ChamferBox:
	var cb := ChamferBox.new(pad)
	cb.cut = cut
	cb.corner = ChamferBox.Corner.TOP_RIGHT if cut > 0 else ChamferBox.Corner.NONE
	cb.fill = top
	cb.fill_end = bottom
	cb.line = border
	cb.accent = accent
	cb.emboss = 0.20 if cut == 0 else 0.36
	cb.mouse_filter = Control.MOUSE_FILTER_PASS
	return cb

## 给任意控件加切角/矩形皮肤（画在宿主底下，宿主自己的文字/子节点都在它上面）
## cut = 0 时是硬边直角（按钮用这个）
func skin(host: Control, cut: int = 0, fill_alpha: float = 0.0, border: Color = LINE,
		accent: Color = Color(0, 0, 0, 0)) -> ChamferBox:
	var cb := ChamferBox.new(0)
	cb.cut = cut
	cb.corner = ChamferBox.Corner.TOP_RIGHT if cut > 0 else ChamferBox.Corner.NONE
	cb.fill = Color(PANEL.r, PANEL.g, PANEL.b, fill_alpha) if fill_alpha > 0.0 else Color(0, 0, 0, 0)
	cb.line = border
	cb.accent = accent
	cb.emboss = 0.85 if cut > 0 else 0.35
	cb.show_behind_parent = true
	host.add_child(cb)
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return cb

## 给切角面板点亮小件（角括号 / 注册角标 / 上缘刻度尺），画在边框留白里
func marks(host: Control, brackets: bool = true, reg: bool = true,
		ruler: bool = false, arm: float = 12.0) -> Control:
	if host is ChamferBox:
		host.marks_arm = arm if brackets else 0.0
		host.marks_reg = reg
		host.marks_ruler = ruler
		host.queue_redraw()
	return host

# ── 装饰层工具 ──────────────────────────────────────────────────────────

## 在宿主里铺一层满框装饰控件（不吃鼠标）
func _layer(host: Control) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

## 浮雕双线覆盖层：顶部内高光 + 右侧内暗影 + 底部内暗影（画在内容下面）
func emboss(host: Control, hi: float = 0.85, shade: float = 0.55) -> Control:
	if host == null:
		return null
	var c := _layer(host)
	c.draw.connect(func() -> void:
		var w := c.size.x
		var h := c.size.y
		if w <= 3.0 or h <= 3.0:
			return
		c.draw_line(Vector2(1.0, 1.5), Vector2(w - 1.0, 1.5), Color(HI.r, HI.g, HI.b, hi), 1.0)
		c.draw_line(Vector2(1.5, 1.0), Vector2(1.5, h - 1.0), Color(1, 1, 1, hi * 0.10), 1.0)
		c.draw_line(Vector2(w - 1.5, 1.0), Vector2(w - 1.5, h - 1.0), Color(0, 0, 0, shade), 1.0)
		c.draw_line(Vector2(1.0, h - 1.5), Vector2(w - 1.0, h - 1.5), Color(0, 0, 0, shade * 0.7), 1.0)
	)
	host.move_child(c, 0)
	return c

## L 形角括号：24×24 盒子里只画 12px 直角臂，左上 + 右下（与注册角标错开四个角）
func corner_brackets(arm: float = 12.0, color: Color = Color(1, 1, 1, 0.40), inset: float = 8.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var h := c.size.y
		if w < arm * 2.0 or h < arm * 2.0:
			return
		var a := arm
		var i := inset
		c.draw_line(Vector2(i, i), Vector2(i + a, i), color, 1.0)
		c.draw_line(Vector2(i, i), Vector2(i, i + a), color, 1.0)
		c.draw_line(Vector2(w - i, h - i), Vector2(w - i - a, h - i), color, 1.0)
		c.draw_line(Vector2(w - i, h - i), Vector2(w - i, h - i - a), color, 1.0)
	)
	return c

## 注册角标：8×8 空心方块，1px，默认只画左下（右上让给切角，避免撞车）
func reg_mark(px: float = 8.0, inset: float = 16.0, color: Color = Color(1, 1, 1, 0.25),
		top_right: bool = false) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var h := c.size.y
		if w < (px + inset) * 2.0 or h < (px + inset) * 2.0:
			return
		if top_right:
			c.draw_rect(Rect2(w - inset - px, inset, px, px), color, false, 1.0)
		c.draw_rect(Rect2(inset, h - inset - px, px, px), color, false, 1.0)
	)
	return c

## 编号小字：NO.0471 // ARCHIVE（拉丁大写 + 0.08em 字距）
func index_label(no: String, tag: String = "", size: int = 12,
		color: Color = Color(1, 1, 1, 0.45)) -> Label:
	var l := latin(("NO." + no + ("  //  " + tag if tag != "" else "")), size, color, false)
	l.add_theme_font_override("font", spaced_font(maxi(1, int(round(size * 0.08)))))
	return l

## 刻度尺：一条 1px 基线 + 每 step px 一个 tick 高的短刻
func ruler_ticks(step: float = 8.0, tick: float = 3.0,
		color: Color = Color(1, 1, 1, 0.16)) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(0, tick + 1.0)
	c.draw.connect(func() -> void:
		var w := c.size.x
		if w <= 1.0:
			return
		c.draw_line(Vector2(0, 0.5), Vector2(w, 0.5), color, 1.0)
		var x := 0.0
		while x < w - 0.5:
			c.draw_line(Vector2(x + 0.5, 0.5), Vector2(x + 0.5, 0.5 + tick), color, 1.0)
			x += step
	)
	return c

## 面板内部水平扫描线（1px 亮 / 2px 空）
func scan_overlay(alpha: float = 0.06) -> Control:
	return _tiled(_scan_tex(), alpha)

## 满宽刻度尺（放在 VBox 里当分隔用，高 4px）
func deco_rule(step: float = 8.0, tick: float = 3.0,
		color: Color = Color(1, 1, 1, 0.14)) -> Control:
	return ruler_ticks(step, tick, color)

## 一次给面板配齐小件。o 可用键：
##   emboss(0.85) / brackets(true) / reg(true) / ruler(false) / scan(0.0) / arm(12)
##   ChamferBox 自己会画浮雕，传 {"emboss": 0.0} 关掉这一层
func deco(host: Control, o: Dictionary = {}) -> void:
	if host == null:
		return
	var ea := float(o.get("emboss", 0.85))
	if ea > 0.0:
		emboss(host, ea)
	if float(o.get("scan", 0.0)) > 0.0:
		_layer(host).add_child(_fill_tiled(scan_overlay(float(o.get("scan", 0.0)))))
	var brackets := bool(o.get("brackets", true))
	var reg := bool(o.get("reg", true))
	var ruler := bool(o.get("ruler", false))
	var arm := float(o.get("arm", 12.0))
	if host is ChamferBox:
		# 切角面板：小件直接画在边框留白里，不会压到内容
		marks(host, brackets, reg, ruler, arm)
		return
	if ruler:
		var rw := _layer(host)
		var r := ruler_ticks()
		rw.add_child(r)
		r.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		r.offset_bottom = 4.0
	if brackets:
		host.add_child(corner_brackets(arm))
	if reg:
		host.add_child(reg_mark())

## 让一个已铺满的 texture 控件填满宿主
func _fill_tiled(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

# ── 三层纹理底（程序化，不下载图片）──────────────────────────────────────
var _tex_twill: Texture2D = null
var _tex_dots: Texture2D = null
var _tex_scan: Texture2D = null

## 45° 斜纹 twill：8×8 可无缝平铺，含 2 个 4px 周期
func _twill_tex() -> Texture2D:
	if _tex_twill == null:
		var n := 8
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for y in n:
			for x in n:
				if (x + y) % 4 == 0:
					img.set_pixel(x, y, Color(1, 1, 1, 1))
		_tex_twill = ImageTexture.create_from_image(img)
	return _tex_twill

## 半调点阵 halftone：8×8 一个 2×2 圆点（点距 8px）
func _dots_tex() -> Texture2D:
	if _tex_dots == null:
		var n := 8
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for pos in [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4), Vector2i(4, 4)]:
			img.set_pixel(pos.x, pos.y, Color(1, 1, 1, 1))
		_tex_dots = ImageTexture.create_from_image(img)
	return _tex_dots

## 水平扫描线：1px 亮 / 2px 空（8px 内 3 条，等效周期 3px）
func _scan_tex() -> Texture2D:
	if _tex_scan == null:
		var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for y in 8:
			if y % 3 == 0:
				for x in 8:
					img.set_pixel(x, y, Color(1, 1, 1, 1))
		_tex_scan = ImageTexture.create_from_image(img)
	return _tex_scan

## 平铺绘制一张纹理瓦片（GPU 平铺，一条绘制指令）
func _tiled(tex: Texture2D, alpha: float) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.modulate = Color(1, 1, 1, alpha)
	c.draw.connect(func() -> void:
		c.draw_texture_rect(tex, Rect2(Vector2.ZERO, c.size), true)
	)
	return c

## 三层纹理叠底：45° 斜纹 + 半调点阵 + 水平扫描线（铺满，纯装饰）
func texture_backdrop(twill_a: float = 0.045, dots_a: float = 0.030, scan_a: float = 0.034) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fill_tiled(_tiled(_twill_tex(), twill_a)))
	root.add_child(_fill_tiled(_tiled(_dots_tex(), dots_a)))
	root.add_child(_fill_tiled(_tiled(_scan_tex(), scan_a)))
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root

## 页面外框：内缩一圈的单侧大倒角（右上）HUD 描边 + 角部短刻
func frame_overlay(inset: float = 22.0, cut: float = 48.0, color: Color = LINE) -> Control:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.resized.connect(g.queue_redraw)
	g.draw.connect(func() -> void:
		var w := g.size.x
		var h := g.size.y
		var x0 := inset
		var y0 := inset
		var x1 := w - inset
		var y1 := h - inset
		if x1 - x0 < cut * 1.5 or y1 - y0 < cut * 1.5:
			return
		var pts := PackedVector2Array([
			Vector2(x0, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut),
			Vector2(x1, y1), Vector2(x0, y1), Vector2(x0, y0),
		])
		g.draw_polyline(pts, color, 1.0, true)
		var tick := Color(color.r, color.g, color.b, minf(1.0, color.a * 3.0))
		g.draw_line(Vector2(x0, y1 - 46.0), Vector2(x0, y1), tick, 2.0)
		g.draw_line(Vector2(x0, y1), Vector2(x0 + 46.0, y1), tick, 2.0)
		g.draw_line(Vector2(x1 - 46.0, y0), Vector2(x1 - cut, y0), tick, 2.0)
	)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return g

## 六边形微网格背景（极低透明度铺满，做底纹用；加在页面最底层）
func hex_backdrop(alpha: float = 0.025, r: float = 15.0) -> Control:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := Color(0.72, 0.80, 0.92, alpha)
	var step_x := r * 1.5
	var step_y := sqrt(3.0) * r
	g.resized.connect(g.queue_redraw)
	g.draw.connect(func() -> void:
		var w := g.size.x
		var h := g.size.y
		if w <= 0.0 or h <= 0.0:
			return
		var col_i := 0
		var x := -step_x
		while x < w + step_x:
			var y := -step_y if (col_i % 2) == 1 else -step_y * 0.5
			while y < h + step_y:
				var hex := PackedVector2Array()
				for i in 7:
					var a := deg_to_rad(60.0 * float(i) - 30.0)
					hex.append(Vector2(x + cos(a) * r * 0.94, y + sin(a) * r * 0.94))
				g.draw_polyline(hex, col, 1.0, true)
				y += step_y
			x += step_x
			col_i += 1
	)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return g

## 通用底色：冷灰到冷黑、叠加暖色斜切面与低对比纹理，全部在本地绘制。
func field_backdrop() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := gradient_rect([Color("26353d"), Color("171e27"), BG], Vector2(0.72, 0.88))
	root.add_child(g)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plate := _layer(root)
	plate.resized.connect(plate.queue_redraw)
	plate.draw.connect(func():
		var w := plate.size.x
		var h := plate.size.y
		if w < 1.0 or h < 1.0:
			return
		var a := Vector2(w * 0.58, 0)
		var b := Vector2(w * 0.19, h)
		var c := Vector2(w * 0.26, h)
		var d := Vector2(w * 0.65, 0)
		var lit := Color(GOLD.r, GOLD.g, GOLD.b, 0.15)
		var fade := Color(GOLD.r, GOLD.g, GOLD.b, 0.018)
		plate.draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([lit, fade, fade, lit]))
		plate.draw_line(a, b, Color(GOLD.r, GOLD.g, GOLD.b, 0.24), 1.0, true)
		plate.draw_line(d, c, Color(1, 1, 1, 0.07), 1.0, true)
		# 斜切边缘的标尺刻线随画布缩放，不参与布局。
		for i in 12:
			var q := d.lerp(c, 0.08 + float(i) * 0.026)
			plate.draw_line(q, q + Vector2(12 if i % 4 == 0 else 6, 0), Color(1, 1, 1, 0.20), 1.0)
	)
	root.add_child(texture_backdrop(0.075, 0.05, 0.038))
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root

## 页面底板：压暗全局渐变 + 六边形微网格 + 切角 HUD 外框
## 加在页面最底层，纯装饰不吃鼠标
func page_chrome(darken: float = 0.9, hex_alpha: float = 0.025, frame_inset: float = 22.0) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var veil := ColorRect.new()
	veil.color = Color(BG.r, BG.g, BG.b, darken * 0.32)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(veil)
	root.add_child(hex_backdrop(hex_alpha))
	root.add_child(frame_overlay(frame_inset))
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root

## 1px 细线分隔
func hline(color: Color = LINE, px: int = 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, px)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## 强调竖条 / 短横条
func bar(color: Color = GOLD, w: int = 3, h: int = 0) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(w, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

# ── 动效 ────────────────────────────────────────────────────────────────
## 面板弹入：EXPO + EASE_OUT，600ms（只动 alpha 与 scale，不碰布局）
func pop_in(node: Control, dur: float = 0.6, delay: float = 0.0) -> void:
	if node == null or not node.is_inside_tree():
		return
	node.pivot_offset = node.size * 0.5
	if not node.has_meta("pivot_hooked"):
		node.set_meta("pivot_hooked", true)
		node.resized.connect(func() -> void: node.pivot_offset = node.size * 0.5)
	node.modulate.a = 0.0
	node.scale = Vector2(0.985, 0.985)
	var tw := node.create_tween()
	tw.set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(node, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(node, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).set_delay(delay)

## 悬停微缩放（1.02~1.03），150ms；按下回到 1.0
func hover_scale(node: Control, amt: float = 1.025) -> void:
	if node == null:
		return
	node.pivot_offset = node.size * 0.5
	node.set_meta("hs_amt", amt)
	if not node.has_meta("hs_hooked"):
		node.set_meta("hs_hooked", true)
		node.resized.connect(func() -> void: node.pivot_offset = node.size * 0.5)
		node.mouse_entered.connect(func() -> void: _scale_to(node, float(node.get_meta("hs_amt", 1.025))))
		node.mouse_exited.connect(func() -> void: _scale_to(node, 1.0))

func _scale_to(node: Control, to: float) -> void:
	if node == null or not node.is_inside_tree():
		return
	var tw := node.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2(to, to), 0.15)

# ── 字体 ────────────────────────────────────────────────────────────────
## 通用标题与粗体用思源宋体；能力名另用优设标题黑。
const ABILITY_DISPLAY_FONT := preload("res://Assets/Fonts/YouSheBiaoTiHei.ttf")
const HEAD_FONT := preload("res://Assets/Fonts/SourceHanSerifCN-Bold.otf")
const NUMERIC_FONT := preload("res://Assets/Fonts/Bender.otf")
const LATIN_FONT := preload("res://Assets/Fonts/NovecentoWide.otf")

var _ability_title_font: FontVariation

func head_font() -> Font:
	return HEAD_FONT

func ability_title_font() -> Font:
	if _ability_title_font == null:
		_ability_title_font = FontVariation.new()
		_ability_title_font.base_font = ABILITY_DISPLAY_FONT
		_ability_title_font.fallbacks = [HEAD_FONT]
	return _ability_title_font

func ability_title(text: String, _size: int = 16, color: Color = TEXT) -> Label:
	var label := make_label(text, FONT_MAIN, color)
	label.add_theme_font_override("font", ability_title_font())
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

## 拉宽字距：**只给拉丁大写**用（中文标题字距归零）
func spaced_font(spacing: int = 4) -> Font:
	var fv := FontVariation.new()
	fv.base_font = LATIN_FONT
	fv.fallbacks = [HEAD_FONT]
	fv.spacing_glyph = spacing
	return fv

## 每个控件保留设计字号；实时更新时始终从基准计算，不重建界面或累乘比例。
const UI_FONT_GROUP := &"scaled_ui_fonts"
const FONT_MAIN := 24
const FONT_DETAIL := 19
const FONT_MARK := 16
const UI_THEME := preload("res://Assets/Theme.tres")

func font_px(base: int) -> int:
	return roundi(base * int(Settings.value("font_scale")) / 100.0)

func set_ui_font_size(control: Control, design_size: int) -> void:
	# Compatibility for the original design sizes passed by the screen factories.
	set_font_role(control, FONT_MARK if design_size <= 12 else (FONT_DETAIL if design_size <= 15 else FONT_MAIN))

func set_font_role(control: Control, base: int) -> void:
	control.set_meta(&"design_font_size", base)
	control.add_to_group(UI_FONT_GROUP)
	refresh_ui_font(control)

func refresh_ui_font(control: Control) -> void:
	if not control.has_meta(&"design_font_size"):
		return
	var px := font_px(int(control.get_meta(&"design_font_size")))
	if control is RichTextLabel:
		for slot in [&"normal_font_size", &"bold_font_size", &"italics_font_size", &"bold_italics_font_size", &"mono_font_size"]:
			control.add_theme_font_size_override(slot, px)
	else:
		control.add_theme_font_size_override(&"font_size", px)

func refresh_ui_fonts() -> void:
	UI_THEME.set_default_font_size(font_px(FONT_MAIN))
	UI_THEME.set_font_size(&"font_size", &"TooltipLabel", font_px(FONT_DETAIL))
	for control in get_tree().get_nodes_in_group(UI_FONT_GROUP):
		refresh_ui_font(control)

## 拉丁小标：强制大写 + 0.16em 字距（wide = 0.22em，活动名/大标用）
func latin(text: String, size: int = 12, color: Color = DIM2, wide: bool = false) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	set_ui_font_size(l, size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", spaced_font(int(round(size * (0.22 if wide else 0.16)))))
	return l

## 把任意控件（Label / Button / RichTextLabel）切到标题字体
func use_head(node: Node, size: int = 20) -> void:
	if node == null:
		return
	if node is RichTextLabel:
		var rt: RichTextLabel = node
		rt.add_theme_font_override("bold_font", head_font())
		rt.add_theme_font_override("normal_font", head_font())
		set_ui_font_size(rt, size)
		return
	var c: Control = node as Control
	if c == null:
		return
	c.add_theme_font_override("font", head_font())
	set_ui_font_size(c, size)

## 直接造一个标题标签
func head(text: String, size: int = 22, color: Color = TEXT) -> Label:
	var l := make_label(text, size, color)
	use_head(l, size)
	return l

## 规则文本配色重映射：RuleText 吐出的旧 Notion 色 → 新三色板（只换色号，不动文案/结构）
const TEXT_REMAP := {
	"6fb4ff": "8fa8bf",   # 移动 / 位置 / 距离 / 跳跃 → 冷钢蓝（信息色，非交互）
	"e2606b": "bd2d48",   # 攻击 / 伤害 / 受到 / 击败 → 警示红
	"f28aa8": "d0af62",   # 战术 / 力量 / 缓冲 → 金中档
	"b98cff": "f2d79a",   # 被动 / 点燃 / 专属 → 金亮档
	"e8c46a": "ebc874",   # 调度 / 任务 / 占领 / 招募 / 装备 → 主金
	"5fc7c0": "6fbf8f",   # 防护 / 恢复 / HP → 绿
	"f0a95e": "d0af62",   # 统领 / 操控 / 能力 → 金中档
}

## 把一段已生成的 BBCode 里的旧色号替换成新色号
func retext(s: String) -> String:
	var out := s
	for k in TEXT_REMAP:
		out = out.replace(k, String(TEXT_REMAP[k]))
	return out

## 大标题：标题字体，**中文不加字距**（spacing 参数保留只为调用兼容，不再生效）
func title(text: String, size: int = 30, color: Color = TEXT, spacing: int = 0) -> Label:
	var l := make_label(text, size, color)
	l.add_theme_font_override("font", head_font())
	return l

func make_label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	set_ui_font_size(l, size)
	l.add_theme_color_override("font_color", color)
	if size >= 18:
		l.add_theme_font_override("font", head_font())
	return l

func make_rich(text: String, size: int = 16, wrap: bool = true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = text
	r.add_theme_font_override("bold_font", HEAD_FONT)
	set_ui_font_size(r, size)
	r.add_theme_color_override("default_color", TEXT)
	if not wrap:
		r.autowrap_mode = TextServer.AUTOWRAP_OFF
	return r

## 数值统一染金：有数字就用金色，否则用给定颜色
func value_color(v: String, fallback: Color = TEXT) -> Color:
	for i in v.length():
		var ch := v[i]
		if ch >= "0" and ch <= "9":
			return BLUE_NUM
	return fallback

func body_label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var label := make_label(text, size, color)
	label.remove_theme_font_override("font")
	return label

func make_panel(border: Color = LINE, radius: int = 8, alpha: float = 1.0) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", panel_style(alpha, border, radius))
	return p

## 按钮：硬边直角（不切角）。金 = 选中/主行动；青 = 悬停/聚焦/可按
func button(text: String, size: int = 16, primary: bool = false, in_map: bool = false) -> Button:
	var b := TouchButton.new()
	b.in_map = in_map
	b.text = text
	# 背景与描边全部交给皮肤，按钮本体只负责文字与留白
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var se := StyleBoxEmpty.new()
		se.content_margin_left = 18
		se.content_margin_right = 18
		se.content_margin_top = 8
		se.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, se)
	b.add_theme_color_override("font_color", GOLD if primary else TEXT)
	b.add_theme_color_override("font_hover_color", CYAN)
	b.add_theme_color_override("font_pressed_color", GOLD_HOT)
	b.add_theme_color_override("font_focus_color", GOLD if primary else TEXT)
	b.add_theme_color_override("font_disabled_color", DIM2)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.set_border_width_all(2)
	var light := preload("res://Scripts/FeedbackLight.gd")
	focus.border_color = light.FOCUS
	focus.shadow_color = Color(light.FOCUS, 0.28)
	focus.shadow_size = 5
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	b.add_theme_stylebox_override("focus", focus)
	use_head(b, FONT_MAIN if primary else size)
	var sk := skin(b, 0, 0.92 if primary else 0.03, GOLD_DIM if primary else LINE2, Color(0, 0, 0, 0))
	if primary:
		sk.fill = Color(CYAN_DEEP.r, CYAN_DEEP.g, CYAN_DEEP.b, 0.85)
		sk.line = Color(GOLD_DIM.r, GOLD_DIM.g, GOLD_DIM.b, 0.5)
	sk.hot = Color(CYAN.r, CYAN.g, CYAN.b, 0.85)
	sk.press_fill = Color(CYAN_DEEP.r, CYAN_DEEP.g, CYAN_DEEP.b, 0.9)
	b.mouse_entered.connect(func() -> void: sk.set_over(true))
	b.mouse_exited.connect(func() -> void: sk.set_over(false))
	b.button_down.connect(func() -> void: sk.set_down(true))
	b.button_up.connect(func() -> void: sk.set_down(false))
	if not touch_ui():
		hover_scale(b, 1.02)
	return b

func avatar_texture(path: String) -> Texture2D:
	var resolved := preload("res://Scripts/SPortraitAssets.gd").resolve_avatar_path(path)
	if resolved == "" or not ResourceLoader.exists(resolved, "Texture2D"):
		return null
	return ResourceLoader.load(resolved, "Texture2D") as Texture2D

## 藏品/装备图标：优先用 prts 原图（res://Assets/Relics/<no>.png），缺失时退回程序绘制的徽记
func relic_icon(relic_name: String, no: int, px: int = 72) -> Control:
	var p := chamfer_card(10, 0.97, GOLD_DEEP, Color(0, 0, 0, 0), 4)
	p.custom_minimum_size = Vector2(px, px)
	p.tooltip_text = "◆" + str(no) + " " + relic_name
	var art := "res://Assets/Relics/%d.png" % no
	if ResourceLoader.exists(art):
		var tr := TextureRect.new()
		tr.texture = load(art)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(px - 8, px - 8)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.add_child(tr)
		return p
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	var core := relic_name.substr(0, mini(2, relic_name.length()))
	var l := make_label(core, int(px * 0.30), GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var n := make_label("◆" + str(no), int(px * 0.17), GOLD_DEEP)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	p.add_child(v)
	return p
