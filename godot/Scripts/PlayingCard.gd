extends Control
## 扑克牌视觉组件：手牌、弃牌堆、升级区共用同一组花色和牌面符号。

const Glow := preload("res://Scripts/CardPlayGlow.gd")
const FORMAT := Vector2(132, 186)
const FRAME := [Vector2(1, 1), Vector2(112, 1), Vector2(131, 20), Vector2(131, 185), Vector2(10, 185), Vector2(1, 176)]
const INK := {"S": Color("8bbaff"), "H": Color("f494bc"), "D": Color("f8af66"), "C": Color("78d6a0")}
const TRACK := {"S": "SPADE", "H": "HEART", "D": "DIAMOND", "C": "CLUB"}
const TRACK_NO := {"S": "01", "H": "02", "D": "03", "C": "04"}
var card: Dictionary = {}
var mode := "" # ready / discard / pass / disabled；仅显示状态，不决定规则。
var compact := false
var play_glow: Glow
var picked := false:
	set(value):
		if picked != value:
			picked = value
			queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	theme_changed.connect(func(): update_minimum_size(); queue_redraw())

func _get_minimum_size() -> Vector2:
	if not compact:
		return FORMAT
	var px := App.font_px(App.FONT_MAIN)
	var widest := App.NUMERIC_FONT.get_string_size("10", HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	return Vector2(ceilf(widest.x) + 8, ceilf(widest.y) + 24)

func set_play_glow(enabled: bool) -> void:
	if enabled and not compact and play_glow == null:
		play_glow = Glow.new()
		play_glow.outline = PackedVector2Array(FRAME)
		add_child(play_glow)
	if play_glow != null:
		play_glow.visible = enabled and not compact

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var suit := String(card.get("suit", "S"))
	var ink: Color = INK.get(suit, App.DIM)
	var rank := String(Game.RANK_NAME.get(int(card.get("rank", 0)), "—"))
	if compact:
		_draw_compact(rank, suit, ink)
		return
	if mode == "disabled":
		ink = ink.lerp(Color("8b979f"), 0.52)
	var title_font := App.NUMERIC_FONT
	draw_set_transform(Vector2.ZERO, 0.0, size / FORMAT)
	# 冷金属板、单侧斜切及下沿小缺口，各花色的色彩只进入铭牌与内芯。
	var frame := PackedVector2Array(FRAME)
	var metal_top := Color("283139").lerp(ink, 0.13 if mode == "disabled" else 0.23)
	var metal_end := Color("0e151e")
	var colors := PackedColorArray()
	for v in frame:
		colors.append(metal_top.lerp(metal_end, v.y / FORMAT.y))
	draw_polygon(frame, colors)
	var edge := Color(ink, 0.72)
	if mode == "disabled":
		edge = Color(ink, 0.46)
	elif mode == "ready":
		edge = App.GOLD_HOT
	elif mode == "discard":
		edge = App.RED
	elif mode == "pass":
		edge = App.GOLD_DEEP
	if picked:
		edge = App.CYAN
	var outline := frame.duplicate()
	outline.append(frame[0])
	draw_polyline(outline, edge, 2 if picked or mode == "ready" else 1, true)
	draw_line(Vector2(7, 5), Vector2(109, 5), Color(ink, 0.63), 1.0, true)
	draw_line(Vector2(126, 23), Vector2(126, 178), Color(ink, 0.19), 1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(6, 8), Vector2(37, 8), Vector2(27, 56), Vector2(6, 56)]), Color(ink, 0.13))
	var main_px := App.font_px(App.FONT_MAIN)
	var mark_px := App.font_px(App.FONT_MARK)
	draw_string(title_font, Vector2(8, 6 + title_font.get_ascent(main_px)), rank, HORIZONTAL_ALIGNMENT_LEFT, -1, main_px, App.TEXT)
	_suit_mark(suit, Vector2(20, 56), 9, ink)
	draw_string(App.LATIN_FONT, Vector2(42, 37), TRACK_NO.get(suit, ""), HORIZONTAL_ALIGNMENT_RIGHT, 76, mark_px, ink)
	# 斜织纹限制在内芯矩形内，中心为矢量花色徽章，不依赖字体或外部贴图。
	var plate := Rect2(10, 58, 112, 98)
	draw_rect(plate, Color(ink, 0.045))
	for i in range(-95, 112, 5):
		var from := Vector2(maxi(0, i), 98 - maxi(0, -i))
		var to := Vector2(mini(112, i + 98), maxi(0, i + 98 - 112))
		draw_line(plate.position + from, plate.position + to, Color(ink, 0.10), 1.0)
	var center := Vector2(66, 94)
	for r in [34.0, 29.0]:
		var loop := PackedVector2Array([center + Vector2(0, -r), center + Vector2(r * 1.15, 0), center + Vector2(0, r), center + Vector2(-r * 1.15, 0), center + Vector2(0, -r)])
		if r == 34.0:
			draw_colored_polygon(loop.slice(0, 4), Color(metal_end, 0.88))
		draw_polyline(loop, Color(ink, 0.45 if r == 34.0 else 0.24), 1, true)
	_suit_mark(suit, center, 21, ink)
	draw_string(App.LATIN_FONT, Vector2(4, 158 - App.LATIN_FONT.get_descent(mark_px)), TRACK.get(suit, ""), HORIZONTAL_ALIGNMENT_CENTER, 124, mark_px, ink)
	draw_string(title_font, Vector2(80, 179 - title_font.get_descent(mark_px)), rank, HORIZONTAL_ALIGNMENT_RIGHT, 42, mark_px, ink)

func _draw_compact(rank: String, suit: String, ink: Color) -> void:
	var r := Rect2(Vector2.ONE * 0.5, size - Vector2.ONE)
	draw_rect(r, Color("202933").lerp(ink, 0.14))
	draw_rect(r, Color(ink, 0.64), false, 1)
	draw_line(Vector2(2, 2), Vector2(size.x - 2, 2), ink, 1)
	var px := App.font_px(App.FONT_MAIN)
	var baseline := 3 + App.NUMERIC_FONT.get_ascent(px)
	draw_string(App.NUMERIC_FONT, Vector2(0, baseline), rank, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, App.TEXT)
	var top := baseline + App.NUMERIC_FONT.get_descent(px)
	_suit_mark(suit, Vector2(size.x * 0.5, (top + size.y) * 0.5), minf(size.x * 0.24, (size.y - top) * 0.38), ink)

func _suit_mark(suit: String, pos: Vector2, r: float, col: Color) -> void:
	match suit:
		"D":
			draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(0.78 * r, 0), pos + Vector2(0, r), pos + Vector2(-0.78 * r, 0)]), col)
		"C":
			# 同色内芯填满三瓣之间的留白，并连接下方的梗。
			draw_circle(pos + Vector2(0, -0.02) * r, r * 0.30, col)
			for v in [Vector2(0, -0.54), Vector2(-0.46, 0.07), Vector2(0.46, 0.07)]:
				draw_circle(pos + v * r, r * 0.44, col)
			_stem(pos, r, col)
		"H", "S":
			var d := 1.0 if suit == "H" else -1.0
			draw_circle(pos + Vector2(-0.41, -0.33 * d) * r, r * 0.49, col)
			draw_circle(pos + Vector2(0.41, -0.33 * d) * r, r * 0.49, col)
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-0.86, -0.12 * d) * r, pos + Vector2(0.86, -0.12 * d) * r, pos + Vector2(0, 0.97 * d) * r]), col)
			if suit == "S":
				_stem(pos, r, col)

func _stem(p: Vector2, r: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(-0.14, 0.22) * r, p + Vector2(0.14, 0.22) * r, p + Vector2(0.32, 0.91) * r, p + Vector2(-0.32, 0.91) * r]), c)
