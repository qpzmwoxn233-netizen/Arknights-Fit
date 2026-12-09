extends Control
## A passive corner card, not a modal. The slanted reveal clips both the illustration and the frame.
const Assets := preload("res://Scripts/KillPortraitAssets.gd")
const Style := preload("res://Scripts/BattleFxStyle.gd")
const Copy := preload("res://Scripts/CutInText.gd")
var cue: Dictionary = {}
var age := 0.0
var duration := 0.0 # Assigned by BattlePresentation for each cue.
var reduced := false
var text_layout: Copy
var _layout_key: Array = []
var _portraits: Dictionary = {}
var drawn_portrait: Texture2D

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func portrait(key: String) -> Texture2D:
	if not _portraits.has(key):
		_portraits[key] = Assets.portrait(key)
		if _portraits.size() > 8:
			_portraits.erase(_portraits.keys().front())
	return _portraits[key]

func caption() -> String:
	var killer_name: String = cue.get("name", "")
	return "敌人退场" if killer_name.is_empty() else killer_name

func _draw_portrait(tex: Texture2D, box: Rect2, edge_x: float, bevel: float, dir: float, alpha: float) -> void:
	# The source crop runs from the head to the waist. Anchor that waist to
	# the actual lower border, including when a longer credit makes the card taller.
	var left := box.position.x + box.size.x * 0.50
	var top := box.position.y + 1.0
	var bottom := box.end.y - 1.0
	var fitted := tex.get_size() * ((bottom - top) / tex.get_height())
	var center_x := (left + box.end.x - 10.0) * 0.5
	var dest := Rect2(Vector2(center_x - fitted.x * 0.5, bottom - fitted.y), fitted)
	var panel := PackedVector2Array([Vector2(left, top), Vector2(box.end.x - 1, top),
		Vector2(box.end.x - 20, bottom), Vector2(left, bottom)])
	var image_rect := PackedVector2Array([dest.position, Vector2(dest.end.x, dest.position.y),
		dest.end, Vector2(dest.position.x, dest.end.y)])
	var clipped := Geometry2D.intersect_polygons(panel, image_rect)
	if clipped.is_empty():
		return
	var poly := _wipe(clipped[0], box, edge_x, bevel, dir)
	if poly.size() < 3:
		return
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	for v in poly:
		uv.append((v - dest.position) / dest.size)
		colors.append(Color(1, 1, 1, alpha))
	draw_polygon(poly, colors, uv, tex)
	drawn_portrait = tex

## The same bounds used to draw the card, including its outline tolerance for overlap tests.
func card_rect(data: Dictionary) -> Rect2:
	if data.is_empty():
		return Rect2()
	var view := (get_parent_control().get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()).intersection(Rect2(Vector2.ZERO, size))
	var font_scale := float(Settings.value("font_scale")) / 100.0
	var span := maxf(1, minf(view.size.x - 24, clampf(view.size.x * 0.45, 414, 620) * maxf(1, font_scale)))
	var cache := [span, Settings.value("font_scale"), data.get("skin"), data.get("name"), data.get("cause"),
		data.get("credit"), data.get("count"), data.get("boss"), data.get("enemy")]
	if cache != _layout_key:
		_layout_key = cache
		_layout_text(data, span)
	var height := text_layout.height + 26
	var y := minf(101 if App.touch_ui() else 89, maxf(4, view.size.y - height - 8))
	return Rect2(view.position + Vector2(view.size.x - span - 12, y), Vector2(span, height))

func _layout_text(data: Dictionary, span: float) -> void:
	var colors := Style.profile(data.skin)
	var ink := Color(colors[1])
	var light := Color(colors[2])
	var has_portrait := portrait(data.skin) != null
	var width := maxf(1, span - 48)
	var top_width := maxf(1, span * 0.50 - 32) if has_portrait else width
	text_layout = Copy.new()
	text_layout.add(("BOSS  //  " if data.boss else "K.O.  //  ") + String(colors[3]), App.LATIN_FONT, App.FONT_MARK, top_width, ink)
	var actor := String(data.get("name", ""))
	text_layout.add("敌人退场" if actor.is_empty() else actor, App.head_font(), App.FONT_MAIN, top_width, Color("f4f0e4"))
	if not actor.is_empty():
		var tagline := "击破 ×%d" % data.count if int(data.count) > 1 else ("决战目标 击破" if data.boss else "击破 / " + String(data.enemy))
		text_layout.add(tagline, App.head_font(), App.FONT_DETAIL, top_width, light)
		if data.cause in ["burn", "hp_loss"]:
			text_layout.add("余烬 · 演出归属" if data.cause == "burn" else "切割 · 演出归属", App.head_font(), App.FONT_MARK, top_width, ink)
	if has_portrait:
		text_layout.height = maxf(112, text_layout.height)
	text_layout.add(Game.credit_text(data.get("credit", {})), App.head_font(), App.FONT_MAIN, top_width, Color.WHITE, 10)

func _draw() -> void:
	drawn_portrait = null
	if cue.is_empty():
		return
	var p: Array = Style.profile(cue["skin"])
	var ink := Color(p[1])
	var edge := Color(p[2])
	var real_portrait := portrait(cue["skin"])
	var has_portrait := real_portrait != null
	var has_actor: bool = not String(cue.get("name", "")).is_empty()
	var box := card_rect(cue)
	var span := box.size.x
	var intro := clampf(age / (0.10 if reduced else 0.15), 0, 1)
	var outro := clampf((duration - age) / 0.16, 0, 1)
	var reveal := minf(ease(intro, 0.42), ease(outro, 0.56))
	var alpha := clampf(minf(intro * 1.9, outro * 1.35), 0, 1)
	if reveal <= 0.0:
		return
	var dir: float = cue.get("facing", 1)
	var bevel := 36.0 if dir > 0 else -36.0
	var solve_edge := box.position.x - absf(bevel) + (box.size.x + absf(bevel) * 2) * reveal if dir > 0 else box.end.x + absf(bevel) - (box.size.x + absf(bevel) * 2) * reveal
	var base := PackedVector2Array([box.position + Vector2(18, 0), Vector2(box.end.x, box.position.y), box.end - Vector2(19, 0), Vector2(box.position.x, box.end.y)])
	var shape := _wipe(base, box, solve_edge, bevel, dir)
	if shape.size() < 3:
		return
	draw_colored_polygon(shape, Color(0.045, 0.056, 0.077, 0.96 * alpha))
	var panel_fill := PackedVector2Array([Vector2(box.position.x + span * 0.58, box.position.y), Vector2(box.end.x, box.position.y), box.end - Vector2(20, 0), Vector2(box.position.x + span * 0.35, box.end.y)])
	_fill_wipe(panel_fill, Color(ink, (0.18 if reduced else 0.29) * alpha), box, solve_edge, bevel, dir)
	for j in range(7):
		var shift := 11.0 * j
		var a := Vector2(box.end.x - 16 - shift, box.position.y + 3)
		var b := Vector2(box.end.x - 55 - shift, box.end.y - 2)
		var band := PackedVector2Array([a, a + Vector2(2, 0), b + Vector2(2, 0), b])
		_fill_wipe(band, Color(ink, 0.2 * alpha), box, solve_edge, bevel, dir)
	if has_portrait:
		_draw_portrait(real_portrait, box, solve_edge, bevel, dir, alpha)
	shape.append(shape[0])
	draw_polyline(shape, Color(edge, 0.75 * alpha), 1.5, true)
	if reveal < 0.49:
		return
	var text_alpha := alpha * smoothstep(0.49, 0.91, reveal)
	text_layout.paint(self, box.position + Vector2(24, 12), text_alpha)

func _fill_wipe(points: PackedVector2Array, ink: Color, bounds: Rect2, edge: float, bevel: float, dir: float) -> void:
	var polygon := _wipe(points, bounds, edge, bevel, dir)
	if polygon.size() >= 3:
		draw_colored_polygon(polygon, ink)

func _wipe(points: PackedVector2Array, bounds: Rect2, edge: float, bevel: float, dir: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a := points[-1]
	var sa := dir * (edge + bevel * ((a.y - bounds.position.y) / bounds.size.y - 0.5) - a.x)
	for b in points:
		var sb := dir * (edge + bevel * ((b.y - bounds.position.y) / bounds.size.y - 0.5) - b.x)
		if (sa >= 0.0) != (sb >= 0.0):
			out.append(a.lerp(b, sa / (sa - sb)))
		if sb >= 0.0:
			out.append(b)
		a = b
		sa = sb
	# At the reveal boundary a two-pixel stripe can collapse to coincident vertices.
	if out.size() >= 3 and Geometry2D.triangulate_polygon(out).is_empty():
		return PackedVector2Array()
	return out
